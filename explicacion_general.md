# Explicación general

El proyecto reto-fosas va en una sola dirección: los datos entran crudos a data/raw, los scripts numerados los limpian y transforman en data/processed, y el reporte lee el resultado de data/final. Cada archivo hace una sola cosa, y aquí explicamos cuál.

> Este archivo se actualiza cada vez que se termina un script: se agrega su explicación paso a paso en "Scripts que ya funcionan".

## Cómo fluye el proyecto

```
Medios (API WordPress)          Base de reportajes            Plataforma de Fosas        INEGI (API)
        │                       (262 verificados)                     │                       │
        ▼                              │                              ▼                       ▼
01b: Descarga notas                    │                     01a: Descarga Plataforma    01c: Catálogo de
        ▼                              │                              │                  municipios y mapa
02: Limpieza                           │                              │                       │
        ▼                              │                              │                       │
03: Extracción con regex   ◄───────────┼──────────────────────────────┼───────────────────────┤
        ▼                              │                              │                       │
04: Clasificación   ◄── conjunto de prueba                            │                       │
        ▼                              │                              │                       │
05: Duplicados                         │                              │                       │
        └──────────────────►  06: Brecha y panel   ◄──────────────────┴───────────────────────┘
                                       ▼
                               reporte.qmd (mapa)
```

Las notas pasan por cinco scripts en cadena (01b a 05).

Desde noviembre de 2026 hay una segunda entrada de texto, los posts de X:

- 01d los baja de una lista cerrada de cuentas con twitterapi.io, un proveedor externo, y los deja en la misma carpeta y con las mismas columnas que las notas de WordPress.
- 01e quita cada mes los posts que sus autores borraron.
- De 02 a 06 los posts siguen el mismo camino que las notas, pero llevan `fuente = "x"`. Si un hallazgo solo viene de X, queda aparte (`solo_x`).

La Plataforma entra por 01a. El catálogo del INEGI (01c) sirve para encontrar municipios en el texto (03), para poner cada hallazgo en el centro de su municipio (06) y para pintar el mapa de calor por municipio (reporte). La base de reportajes es el conjunto de prueba y de entrenamiento del modelo (04) y se suma en 06. Siete scripts quedan fuera del dibujo: 04c entrena los modelos clásicos de machine learning, 07 revisa los resultados, 07b arma la muestra de 100 notas para etiquetar, 07c le pide al modelo E una propuesta de etiqueta para cada una, 08 hace el análisis de texto (palabras, TF-IDF y tópicos), 09 hace las imágenes de la presentación y 00 corre todo cada mes.

### Dónde está el NLP (procesamiento de lenguaje natural)

Casi todo el proyecto trabaja con texto:

- 02 limpia el HTML;
- 03 extrae datos con regex;
- 04 clasifica con cinco modelos de texto:
  - A, un diccionario de regex;
  - B, un LLM local;
  - C, una regresión logística supervisada con TF-IDF, hecha con tidymodels;
  - D, Claude Sonnet 5.5 por la API de Anthropic (04b). Desde el 24 de noviembre de 2026 es la columna final;
  - E, Claude Opus 5.5 por la misma API (04b), para compararlo con D;
- 04c entrena los modelos clásicos de machine learning de la sesión 20 (árbol, random forest, XGBoost, glmnet y un ensamble por stacking) con la misma pregunta que C;
- 07 compara todos los modelos contra las etiquetas hechas a mano, y 07b arma la plantilla para etiquetar a mano 100 notas más;
- 08 hace el análisis exploratorio: lematización, frecuencias, bigramas, TF-IDF por medio y tópicos con LDA;
- con Claude también hacemos tres revisiones que íbamos a hacer a mano:
  - 01f: privacidad de los posts de X;
  - 05b: las pistas que solo vienen de X;
  - 05c: si las ligas traen nombres.

## Variables: qué predecimos (Y) y con qué (X)

En un modelo, la variable Y (objetivo o de respuesta) es lo que queremos saber, y las variables X (predictoras) son los datos con los que el modelo la calcula. En este proyecto cada Y es algo que queremos saber de una nota (quién encontró el sitio, qué hizo la autoridad, cuántas fosas hubo), y la X es siempre el texto de la nota, transformado de forma distinta según el modelo.

### Variables Y

Para saber si un modelo acierta hace falta una etiqueta hecha a mano: alguien leyó la nota y anotó la respuesta correcta. La última columna dice de dónde sale esa etiqueta para cada Y.

| Variable Y | Qué pregunta contesta | Valores | Quién la predice | Para qué la usamos | Etiqueta hecha a mano |
| --- | --- | --- | --- | --- | --- |
| `quien_encontro` | ¿Quién hizo el hallazgo? | `colectivo`, `conjunto`, `autoridad`, `ciudadano_denuncia`, `no_especificado` | Modelos A, B, D y E | El % de hallazgos de colectivos (pregunta 3), el mapa y las gráficas de quién encuentra | Sí: columna `quien_encontro` de la base de 262 hallazgos |
| `respuesta_autoridad` | ¿Qué hizo la autoridad? | `acudio_proceso`, `acudio_con_retraso`, `no_acudio`, `colectivo_proceso_solo`, `amenazas_criminalizacion`, `minimizo_nego`, `no_especificado` | Modelos A, B, D y E | El % de respuestas negativas (pregunta 4) | Sí: columna `respuesta_autoridad` de la base |
| `colectivo` | ¿Lo encontró un colectivo, solo o con la autoridad? | `si`, `no` | Modelo C y los clásicos de 04c (árbol, random forest, XGBoost, glmnet tuneado y stacking). Las respuestas de A, B, D y E se pasan a sí o no para compararlos | Comparar los modelos que aprenden de ejemplos. No entra a las cifras | Sí: sale de `quien_encontro` de la base (`colectivo` o `conjunto` = sí) |
| `cuenta_hallazgo` | ¿La nota reporta el hallazgo de un sitio concreto, con lugar o fecha? | sí o no | La regla de regex de 03 (`menciona_hallazgo`), D y E | Decidir qué notas se cuentan como hallazgo (05) | Todavía no: es una de las columnas de la plantilla de 07b |
| `num_fosas`, `num_cuerpos` | ¿Cuántas fosas y cuántos cuerpos? | Número, o vacío si la nota no lo dice | La regex de 03, D y E | Las fosas con la regla de la Plataforma (05) y la brecha con las fiscalías (06) | Sí: columnas `num_fosas` y `num_cuerpos` de la base (07, sección 1c) |
| `cifra_acumulada` | ¿La cifra es un total de varios días o hallazgos? | sí, no o vacío | D y E | Quedarse con la cifra más reciente de un hallazgo (05) | No |
| `fecha_hallazgo` | ¿Cuándo fue el hallazgo? | AAAA-MM-DD, o vacío | La regex de 03, D y E | Juntar notas del mismo hallazgo (05) y el panel por mes (06) | Sí: columna `fecha_hallazgo` de la base (07, sección 1c) |
| `cve_ent`, `cve_mun` | ¿Dónde fue? | Claves del INEGI (2 y 5 dígitos, como texto) | La regex de 03 con el catálogo del INEGI | El mapa y el panel por estado | Sí: estado y municipio de la base (con ellos se arma la prueba "mismo hallazgo") |
| `tipo_sitio` | ¿Qué tipo de sitio es? | `fosa_clandestina`, `crematorio_clandestino`, `campo_exterminio`, `restos_superficie`, `otro` | La regex de 03 | Contar una fosa cuando la nota no dice cuántas (05) | Sí: columna `tipo_sitio` de la base (todavía no se compara) |
| `habla_de_fosas` | ¿La nota de verdad trata de fosas o restos humanos? | sí o no | El filtro de 02 (5 términos) | Decidir qué notas entran al proyecto | Todavía no: es una de las columnas de la plantilla de 07b |

Dos de estas Y no tenían ninguna etiqueta hecha a mano: `cuenta_hallazgo` y `habla_de_fosas`. Para ellas, 07b arma una plantilla con 100 notas al azar que el equipo etiqueta leyendo cada una, y 07 la evalúa cuando ya esté llena (ver 07b).

### Variables X

| Modelo | Variables X (lo que lee) | Cómo se transforman | Aprende de ejemplos |
| --- | --- | --- | --- |
| A. Diccionario de regex (04) | `texto_min`: título, extracto y contenido en minúsculas y sin acentos | Busca listas de frases (colectivos, autoridades, vecinos) a 80 caracteres o menos de un verbo de hallazgo, y frases de lo que hizo la autoridad | No |
| B. LLM local, gemma3:4b (04) | Título y primeras 250 palabras | El modelo lee el texto con una instrucción que define cada categoría y contesta en JSON | No (ya viene entrenado) |
| C. Regresión logística (04) | `texto` | TF-IDF de las 500 raíces de palabra más frecuentes (minúsculas, sin números, acentos, puntuación ni stopwords; `step_stem`). Son 500 columnas numéricas | Sí: unas 100 notas etiquetadas (70%) |
| Clásicos de 04c | `texto` | La misma receta que C | Sí: las mismas notas que C |
| D. Claude Sonnet 5.5 y E. Claude Opus 5.5 (04b) | Fecha de publicación, si es nota o post, y el texto completo | El modelo lee todo con las definiciones del diccionario y contesta en JSON con categorías fijas | No (ya vienen entrenados) |
| Regex de 03 | `texto_min` y el catálogo del INEGI | Patrones de lugar, fecha, cifras y tipo de sitio | No |

Ningún modelo usa como X el medio, el estado, la fecha ni el autor de la nota: solo lo que dice el texto. Así, si un modelo acierta, es porque leyó bien, y no porque aprendió que un medio o un estado tiene más colectivos.

### Columnas que no son ni Y ni X

Sirven para unir tablas, separar la prueba o contar:

- `medio` e `id`: identifican cada nota. Con ellos se juntan las respuestas de todos los modelos.
- `id_base`: el hallazgo de la base al que corresponde una nota de la prueba. Con él, las notas de un mismo hallazgo quedan siempre del mismo lado (entrenamiento o prueba).
- `texto_usado`: qué tipo de prueba es: la misma nota que la base, otra nota del mismo hallazgo, un post de X o la cita de la base.
- `fuente` y `tipo_fuente`: si es nota de un medio o post de X, y de qué tipo de cuenta.
- `link`: la liga de la nota. Se publica solo si 05c la revisó y no trae el nombre de una víctima.

## Criterios de investigación

Son las decisiones que definen qué cuenta como dato. La sección 6 de 07 las revisa con cifras y las guarda en `outputs/criterios_revision.csv`. Los números son de la corrida del 30 de noviembre de 2026.

| Criterio | Qué decidimos | Por qué | Cómo lo revisamos | Resultado |
| --- | --- | --- | --- | --- |
| Periodo | De enero de 2024 a la fecha | Es la pregunta del reto | Fechas de notas y de hallazgos | Ninguna nota ni hallazgo en las cifras es de antes de 2024 |
| Unidad | Un hallazgo es un sitio (fosa, restos, crematorio o campo de exterminio) en un municipio y una fecha | Es lo que se puede leer en una nota, sin coordenadas ni nombres | La regla de "mismo hallazgo" con varias ventanas de días | Ver abajo |
| Fuentes | La base de 262 revisada a mano, siete medios con API abierta y X (lista cerrada) | Son las fuentes que permiten actualizar cada mes sin romper términos de uso | Spearman por estado contra la Plataforma (sección 2 de 07) | 0.81 contra la prensa y 0.68 contra las fiscalías |
| Búsqueda | 5 búsquedas en WordPress: fosa clandestina, restos humanos, crematorio clandestino, campo de exterminio y osamenta | Son las palabras con que la prensa nombra estos hallazgos | Cuántas notas deja pasar cada paso | 2,332 notas bajadas; 1,967 pasan el filtro de 02 (84%) |
| Filtro de relevancia (02) | La nota se queda si dice fosa(s), restos humanos, osamenta, crematorio o exterminio | Las búsquedas de WordPress traen notas que solo mencionan una palabra suelta | Para cada término, cuántas notas lo traen solo a él y cuántas de esas cuentan un hallazgo | Ver abajo |
| ¿Cuenta un hallazgo? (03 y D) | Verbo de hallazgo y palabra de sitio al inicio de la nota (regla de 03), y D quita lo que no es un hallazgo concreto | El filtro de 02 deja pasar opinión, aniversarios y juicios | Cuántas notas quedan después de cada regla | 864 notas cuentan un hallazgo según 03; D quita 113 (13%) y quedan 751 |
| Mismo hallazgo (05) | Mismo municipio y 3 días o menos entre notas | Un hallazgo sale en varios medios y varios días | Contar los hallazgos con ventanas de 1 a 14 días | 3 días: 482. Con 2 días saldrían 500 (+4%), con 5 días 454 (-6%) y con 7 días 431 (-11%) |
| Conteo de fosas | La regla de la Plataforma: la menor y la mayor cifra de las notas, y 1 si es fosa y no dice cuántas | Así se puede comparar con la Plataforma en la misma unidad | Comparar fosas y cuerpos contra la base (sección 1c de 07) | En las 13 notas con la misma liga que la base, E acierta las fosas en 11 y D en 9 |
| Muestra, no censo | Los porcentajes son de lo que publicó la prensa | No existe un registro nacional completo | Cobertura contra la Plataforma | La base cubre cerca del 31% (2024) y el 41% (2025) de las fosas que registró la prensa |

### Qué encontramos al revisar los términos del filtro

| Término | Notas que lo traen | Notas que solo traen ese término | De esas, % que cuentan un hallazgo (03) | De las que 03 cuenta, % que D confirma |
| --- | --- | --- | --- | --- |
| fosa(s) | 1,057 | 534 | 26% | 79% |
| restos humanos | 911 | 484 | 53% | 85% |
| osamenta | 363 | 126 | 64% | 95% |
| crematorio | 182 | 23 | 61% | 86% |
| exterminio | 310 | 127 | 12% | 87% |

- "Exterminio" casi siempre aparece en notas de contexto (por ejemplo, las que recuerdan el rancho de Teuchitlán): solo el 12% de las notas que lo traen solo a él cuentan un hallazgo. No lo quitamos del filtro porque 03 y D descartan esas notas después, y porque cuando sí hay un campo de exterminio es de los hallazgos más graves.
- "Fosa" sola trae muchas notas que no son de un hallazgo (columnas, juicios, cifras generales); 03 y D también las limpian.
- Conclusión: el filtro de 02 está hecho para no perder hallazgos, aunque deje pasar ruido, y el ruido se quita en 03 y con D. El eslabón que todavía no medimos con etiquetas hechas a mano es justo ese: cuántas notas que 02 deja pasar de verdad hablan de fosas y cuántas cuentan un hallazgo. Para eso es la plantilla de 07b.

### Qué tan sensible es la regla de 3 días

Con 3 días salen 482 hallazgos del scraper. Si la ventana fuera de 2 días saldrían 4% más, y con 5 días, 6% menos. La cifra se mueve poco alrededor de 3 días, así que la regla no cambia las conclusiones. Con 7 o 14 días se juntarían hallazgos que probablemente son distintos (11% y 21% menos). La regla tiene un límite que ya conocíamos: no distingue dos sitios distintos en el mismo municipio en la misma semana, porque a propósito no guardamos coordenadas.

## Archivos de la raíz

| Archivo | Qué hace |
| --- | --- |
| reto-fosas.Rproj | Abre el proyecto en RStudio y fija la carpeta de trabajo en la raíz. Gracias a esto `here()` encuentra todas las rutas. |
| README.md | Resumen del proyecto: pregunta, estructura de carpetas, datos incluidos, cómo correrlo y reglas del equipo. |
| explicacion_general.md | Este documento. Se actualiza cada vez que se termina un script. |
| reporte/guion_presentacion.md | Discurso de la presentación, diapositiva por diapositiva, con preguntas probables. Desde el 27 de noviembre de 2026 sigue las 18 diapositivas de la presentación final. |
| .gitignore | Lista lo que no se sube a GitHub: llaves (.Renviron), historial de R, los archivos pesados de la Plataforma, las notas con texto completo (data/raw/notas/*.csv y data/processed/notas*.csv, que incluye notas_lemas.csv), data/processed/hallazgos.csv (trae ligas sin revisar) el modelo de udpipe (data/raw/udpipe/, 29 MB; 08 lo baja solo) y la plantilla de etiquetado manual (data/raw/etiquetas/, trae ligas). También `data/raw/x/ids_borrados.csv` (ids de posts de X borrados). Los posts de X caen en data/raw/notas/*.csv, así que tampoco se suben. Solo se publican cifras y ligas revisadas. |
| .Renviron | No viene con el proyecto. Se crea con `usethis::edit_r_environ("project")` y guarda llaves de API. Hoy guarda dos llaves: `TWITTERAPI_IO_KEY` (twitterapi.io, para X: 01d y 01e) y `ANTHROPIC_API_KEY` (Claude Sonnet 5.5 y Opus 5.5: 01f, 04b, 05b y 05c; desde el 24 de noviembre de 2026). Nunca se comparte ni va en el código. |

## Datos

Todo lo que está en data/raw se trata como original: los scripts lo leen pero nunca lo sobrescriben. Lo que los scripts producen va a data/processed y, al final, a data/final.

| Archivo | Qué contiene | De dónde sale | Quién lo usa |
| --- | --- | --- | --- |
| data/raw/reportajes/hallazgos_reportajes_2024_2026.csv | 262 hallazgos, uno por fila: fecha, estado, municipio, fosas, cuerpos, quién los encontró, qué hizo la autoridad, liga y cita. 50 filas revisadas por un segundo revisor. | Reportajes de medios serios, capturados y verificados a mano | 03 y 04 (prueba), 06, 07, reporte |
| data/raw/reportajes/Base_fosas_Mexico_2024-2026.xlsx | El libro completo con todas las hojas, fórmulas y la verificación. Los CSV de esta carpeta salen de aquí. | Trabajo previo del equipo | Consulta (07 reproduce su hoja Verificacion) |
| data/raw/reportajes/cifras_estatales.csv | 210 cifras por estado: oficiales, de colectivos y de sociedad civil, cada una con su liga. | Fiscalías, comisiones de búsqueda, colectivos y prensa | Contexto y contraste en el reporte |
| data/raw/reportajes/fuentes.csv | Catálogo de fuentes: qué mide cada una, periodo, acceso y limitaciones, incluidas las descartadas. | Revisión de fuentes | Metodología del reporte |
| data/raw/reportajes/contexto_opacidad.csv | Hechos documentados sobre la falta de registros oficiales. | Prensa y sociedad civil | Reporte |
| data/raw/reportajes/diccionario.csv | Definición de cada variable y sus valores permitidos. | Equipo | Todos los scripts |
| data/raw/pcdf/ | Base de la Plataforma Ciudadana de Fosas (zip con tres CSV: prensa, fiscalías estatales y FGR, por año y municipio). | La descarga 01a de plataformaciudadanadefosas.org | 01a |
| data/raw/notas/ | Notas de medios (`notas_wp_*.csv`) y posts de X (`notas_x_*.csv`, ya sin nombres), un archivo por corrida. | 01b (API de WordPress de cada medio) y 01d (X con twitterapi.io) | 02 |
| data/raw/x/cuentas_x.csv | La lista cerrada de 98 cuentas de X que se buscan: cuenta, nombre, tipo (medio, institucional, ambito), estado de cobertura con su clave, prioridad, seguidores y nota. Se edita a mano. | Armada y verificada el 19 de noviembre de 2026 | 01d |
| data/raw/x/bitacora_descargas.csv | Una fila por corrida de 01d: fechas, cuentas, llamadas, posts y costo. | 01d | Control de gasto |
| data/raw/x/ids_borrados.csv | Ids de posts de X que ya no existen y se quitaron (sin texto). No se sube. | 01e | Control |
| data/raw/inegi/inegi_cnpje2025_forense_2024.csv | Cuerpos no identificados en los servicios forenses por estado en 2024. | INEGI, CNPJE 2025 | Contexto |
| data/raw/inegi/municipios_inegi.csv | Los 2,478 municipios: claves, nombre, población y centroide (lon, lat). | La descarga 01c de la API del INEGI | 03, 04, 06 |
| data/raw/inegi/estados_inegi.geojson | Contorno simplificado de los 32 estados. | La descarga 01c | Reporte (mapa) |
| data/raw/inegi/municipios_inegi.geojson | Contorno simplificado (unos 500 m) de los 2,478 municipios; 4.6 MB. | La descarga 01c | Reporte (mapa de calor por municipio) |
| data/raw/udpipe/ | Modelo de udpipe para español (lematiza y etiqueta el tipo de palabra). No se sube. | 08 lo baja la primera vez | 08 |
| data/raw/etiquetas/etiquetado_1.csv a _4.csv | Las 100 notas de 07b, 25 por archivo, con la propuesta del modelo E (07c) y la columna `revisado`. Traen las ligas, así que no se suben. La plantilla anterior, `etiquetado_manual.csv`, sigue en la carpeta y ya no se usa. | La arma 07b, la llena 07c y la revisa el equipo | 07 (sección 1d) |
| data/processed/etiquetado_propuesta.csv | Lo que propuso el modelo E para cada una de las 100 notas, sin cambios: categorías, números, fecha y municipio, sin título ni liga. | 07c | 07 (cuenta cuántas propuestas corrigió el equipo) |
| data/processed/pcdf_estatal_2024_2025.csv | Fosas y cuerpos por estado según fiscalías, FGR y prensa, con la brecha y una columna que señala dónde la fiscalía no respondió. | Plataforma Ciudadana de Fosas, agregada por estado | 06, 07, reporte |
| data/processed/pcdf_desde_2024.csv | Lo mismo pero por municipio. | Lo crea 01a | 07 (control) |
| data/processed/notas.csv | Notas que sí hablan de fosas o restos, una por fila, con el texto sin HTML (`texto`) y en minúsculas sin acentos (`texto_min`). No se sube a GitHub. | Lo crea 02 | 03 |
| data/processed/notas_extraidas.csv | Las mismas notas con estado, municipio, fecha, cifras, tipo de sitio y si cuentan un hallazgo. No se sube. | Lo crea 03 | 04 |
| data/processed/notas_clasificadas.csv | Lo anterior más quién encontró y qué hizo la autoridad, según el modelo A (regex) y el B (LLM), y la probabilidad de que la nota sea de un colectivo según el modelo C (`prob_colectivo_c`, `colectivo_c`). No se sube. | Lo crea 04 | 05, 08 |
| data/processed/prueba_modelo.csv | Para cada fila del conjunto de prueba: la etiqueta hecha a mano y lo que dijeron los modelos A y B. Sin texto. | Lo crea 04 | 07 |
| data/processed/prueba_modelo_c.csv | Las 41 notas de prueba del modelo C: la etiqueta real (¿colectivo?), la probabilidad y la clase de C, y lo que dijeron A y B en la misma pregunta. Sin texto. | Lo crea 04 | 07 |
| data/processed/prueba_modelo_c_x.csv | Lo mismo en posts de X (prueba aparte): los 46 posts de hallazgos que quedaron en la parte de prueba. Sin texto. | Lo crea 04 | 07 |
| data/processed/modelo_c_validacion_cruzada.csv | Métricas del modelo C en validación cruzada (5 pliegues por hallazgo), con su error estándar y lo que sacaría decir siempre "sí". | Lo crea 04 | 07, reporte |
| data/processed/notas_lemas.csv | Caché de 08: una fila por palabra (sustantivo, adjetivo o verbo) de cada nota, ya lematizada. No trae nombres propios. No se sube. | Lo crea 08 | 08 |
| data/processed/hallazgos.csv | Hallazgos del scraper: las notas del mismo hallazgo juntas en una fila, con sus ligas y las fosas con la regla de la Plataforma (`fosas_bajo`, `fosas_alto`). No se sube. | Lo crea 05 | 05b, 05c, 06 |
| data/processed/notas_claude.csv | Respuestas del modelo D por medio e id: quién, respuesta, si cuenta un hallazgo, fosas, cuerpos, si la cifra es acumulada, fecha, versión de instrucciones y tokens. Sin texto ni nombres. | Lo crea 04b | 04, 07 |
| data/processed/notas_opus.csv | Lo mismo que notas_claude.csv, pero del modelo E (Claude Opus 5.5). Las columnas terminan en `_e`. | Lo crea 04b con `CLAUDE_MODELO=E` | 07 |
| data/processed/prueba_ml_clasico.csv | Las 41 notas de prueba del modelo C con la probabilidad y la clase de cada modelo clásico (árbol, random forest, XGBoost, glmnet y stacking). Sin texto. | Lo crea 04c | 07 |
| data/processed/bitacora_claude.csv | Una fila por corrida con Claude: fecha, modo, modelo, textos, tokens y USD. | 01f, 04b, 05b, 05c | Control de gasto |
| data/processed/triage_pistas_x.csv | Veredicto y confianza de Claude para cada pista que solo viene de X, y si coincide con un hallazgo conocido. Sin texto. | Lo crea 05b | 06 |
| data/processed/revision_ligas.csv | Cada liga de nota de medios: si trae el nombre de una víctima y si se puede publicar. | Lo crea 05c | 06 |
| data/processed/revision_privacidad_x.csv | Cada post de X revisado: si tenía un nombre o era ficha y qué se hizo. Sin texto ni nombres. | Lo crea 01f | 01f (no repetir) |
| data/final/hallazgos_mapa.csv | Todos los hallazgos desde 2024 (base + scraper, sin repetir), con el centroide de su municipio, las fosas con la regla de la Plataforma y, en las pistas de X, el veredicto de Claude. Trae las ligas de la base revisada y las del scraper que Claude revisó. | Lo crea 06 | Reporte, 07 |
| data/final/panel_mes_entidad.csv | Tabla entidad × mes (32 estados × meses desde enero de 2024): hallazgos, % por colectivos, % respuesta negativa y cifras de la Plataforma. | Lo crea 06 | Reporte |

## Scripts que ya funcionan

Funcionan todos. Para correr el proyecto desde cero: 01a, 01b, 01c y 01d (descargas, una vez), luego 02 a 08 en orden (04b antes de 04, y 04c y 07b después de 04), y al final el reporte. Cada mes basta con correr 00; 07 y 08 se corren cuando se quiera actualizar la validación y el análisis de texto, y 09 cuando se quiera rehacer la presentación con datos nuevos.

### 01a_descarga_pcdf.R

Baja la base de la Plataforma Ciudadana de Fosas y la deja en una sola tabla, desde 2024, con las tres fuentes juntas.

1. Define la URL del zip, la carpeta destino con `here()` y el año de inicio (2024).
2. Descarga el zip con `download.file()` solo si no existe, y lo descomprime con `unzip()` sin la carpeta basura `__MACOSX`.
3. Lee los tres CSV con `read_csv()` y los homologa con `transmute()`: misma lista de columnas para prensa, fiscalías y FGR. La prensa trae un rango (bajo y alto) porque cada medio da cifras distintas; en las fiscalías el bajo y el alto son el mismo número.
4. Une las tres con `bind_rows()`, filtra desde 2024 y se queda solo con filas que tengan algún hallazgo.
5. Arma las claves INEGI como texto con `sprintf("%02d")` ("01" en vez de 1) para que después se puedan unir con el mapa.
6. Imprime los totales por fuente y año para comprobar que cuadren con lo publicado (2024: fiscalías 786, FGR 18, prensa 585 a 618).
7. Guarda `data/processed/pcdf_desde_2024.csv`.

### 01b_descarga_notas.R

Baja notas de siete medios usando su API pública de WordPress, igual que en la sesión de APIs: se pide con una URL y regresa un JSON.

1. Parámetros arriba del script: fechas de inicio y fin, la tabla de medios (nombre, dominio, estado que cubre) y los términos de búsqueda ("fosa clandestina", "restos humanos", "crematorio clandestino", "campo de exterminio", "osamenta"). Las fechas se leen con `Sys.getenv()`: si 00 manda las del mes (variables `FECHA_INICIO` y `FECHA_FIN`) se usan esas; si no, desde enero de 2024 hasta hoy.
2. `pedir_pagina()` arma la URL con `paste0()`, la pide con `GET()` y revisa el código de estado: si no es 200, avisa y sigue con lo demás en vez de tronar.
3. `parsear()` convierte el JSON en tabla con `fromJSON()` y se queda con id, fecha, liga, título, extracto y contenido.
4. `descargar()` lee en el encabezado de la respuesta cuántas páginas hay (máximo 100 notas por página) y las pide todas, con una pausa de un segundo entre cada una.
5. Un `for` recorre cada medio y cada término, y junta todo con `bind_rows()`.
6. Una nota puede salir con varios términos: `group_by()` + `summarise()` la deja una sola vez y anota con qué términos salió.
7. Guarda `data/raw/notas/notas_wp_<inicio>_a_<fin>.csv` e imprime cuántas notas hay por medio y por año. La corrida completa (2024 a noviembre de 2026) bajó 2,282 notas.

### 01c_descarga_inegi.R

Baja del INEGI el catálogo de estados y municipios con su API pública (wscatgeo), igual que en la sesión de APIs.

1. Parámetros arriba del script: la dirección de la API, los archivos de salida y cuánto simplificar los contornos (1 km los estados y 500 m los municipios).
2. `pedir_inegi()` pide una dirección con `GET()` y regresa el JSON como texto. El servidor del INEGI a veces corta la conexión con archivos grandes, así que intenta hasta 3 veces con `tryCatch()` antes de detenerse.
3. Pide los 32 estados (`mgee/`) y los convierte en tabla con `fromJSON()`.
4. Un `for` recorre los estados y pide la geometría de sus municipios (`geo/mgem/<estado>`), que lee con `st_read()`. De cada municipio guarda dos cosas:
   - su centro, con `st_centroid()` + `st_coordinates()`;
   - su contorno, simplificado a 500 m con `st_simplify()`. Antes se proyecta a metros (`st_transform(6372)`, la proyección del INEGI para México) y luego se regresa a longitud y latitud (4326).

   Completas, las geometrías pesan más de 100 MB; simplificadas, 4.6 MB.
5. Apila los estados con `do.call(rbind, ...)`, agrega el nombre del estado (unido por clave) y guarda dos archivos: `municipios_inegi.csv` (centros) y `municipios_inegi.geojson` (contornos, con `write_sf()`). Cada uno se escribe solo si no existe, así que agregar el geojson no cambió el CSV (mismo md5).
6. Pide el contorno de los estados (`geo/mgee/`), lo simplifica con `st_simplify()` y lo guarda con `write_sf()` en `estados_inegi.geojson`.
7. Solo baja lo que no existe, así que se puede correr dos veces. Al final revisa:
   - 32 estados y 2,478 municipios;
   - claves de 2 y 5 dígitos;
   - centroides dentro de México;
   - 2,478 contornos de municipio, ninguno vacío.

   Solo 9 municipios no tienen población: son los creados después del Censo 2020.

### 01d_descarga_x.R

Baja posts de X de una lista cerrada de cuentas con twitterapi.io, un proveedor externo (no es la API oficial de X). El profesor nos pidió usar X para tres cosas:

- detectar hallazgos más rápido y con la fecha exacta del post;
- cubrir los estados donde los siete medios casi no llegan;
- tener más ejemplos para el modelo C.

Mismo patrón que 01b: se pide con una URL y regresa un JSON.

1. Parámetros arriba del script. Se leen de variables de entorno, para el piloto y para 00:
   - las fechas (`FECHA_INICIO`, `FECHA_FIN`);
   - el tope de posts (`X_MAX_POSTS`);
   - las prioridades a bajar (`X_PRIORIDADES`, en orden alta, media, baja);
   - si se quiere, solo algunas cuentas (`X_CUENTAS`).

   Arriba también van:
   - la dirección del endpoint (`/twitter/tweet/advanced_search`) y la llave, leída con `Sys.getenv("TWITTERAPI_IO_KEY")` del `.Renviron`;
   - los términos de búsqueda ("fosa clandestina", "fosas clandestinas", "restos humanos", "crematorio clandestino", "hallazgo de cuerpos", "punto de inhumación") con `lang:es -filter:replies`;
   - los créditos por post y por llamada;
   - las regex de privacidad.
2. La lista de cuentas sale de `data/raw/x/cuentas_x.csv`, con 98 cuentas verificadas una por una con `/twitter/user/info` y `/twitter/user/search`:
   - alta (39): medios y comisiones de búsqueda de los estados con 6 hallazgos o menos en la muestra, o con cobertura menor a 25% de lo que registra la prensa. Por ejemplo Hidalgo, Campeche, Tlaxcala, Durango, Chihuahua, Puebla, Colima, Aguascalientes y Tabasco;
   - media (37): cuentas nacionales, organizaciones y periodistas del ámbito, y estados con cobertura regular;
   - baja (22): todas las fiscalías y la FGR, solo como doble verificación porque sus cifras ya están en la Plataforma, y las cuentas de estados bien cubiertos.

   No hay cuentas de colectivos ni de familias, ni búsquedas abiertas fuera de la lista.
3. Bloques de cuentas. `armar_bloques()` junta "from:cuenta1 OR from:cuenta2 …" hasta llenar los 512 caracteres que acepta la API. Los bloques se arman por prioridad, así que si se llega al tope queda sin bajar lo de menor prioridad.
4. Ventanas de un mes. El periodo se parte por mes con `since_time:` y `until_time:` en segundos Unix. `a_unix()` toma la medianoche de la Ciudad de México (UTC-6), así que 2024-01-01 es 1704088800. En periodos largos la API pierde resultados, por eso se parte por mes.
5. Descarga. Un `for` recorre bloques y meses, y un `while` las páginas: hasta 20 posts por página, siguiendo `next_cursor` mientras `has_next_page` sea `TRUE`. `pedir_pagina()` manda la llave en el encabezado `X-API-Key`.
   - Errores 429 y 5xx: reintenta esperando 2, 4, 8, 16 y 32 segundos.
   - Errores 400 a 404 (llave mala o sin créditos): se detiene, pero guarda lo que ya bajó.
   - Tope: se detiene al llegar a `max_posts`.
   - Costo: lleva la cuenta de lo que va gastando.
6. Fecha exacta. `createdAt` viene como "Thu Jan 30 03:20:15 +0000 2025". Se separa con `str_match()`, el mes se traduce con un vector (no con el idioma de la computadora) y se pasa a la hora de la Ciudad de México (`fecha_hora`). El id se guarda como texto: tiene 19 dígitos y como número perdería los últimos.
7. Privacidad, antes de guardar:
   - se quitan los retuits y las fichas de búsqueda completas ("ficha de búsqueda", "#SeBusca", "ayúdanos a localizar"…);
   - `limpiar_post()` quita ligas y @menciones. A los hashtags les quita el "#" y separa las palabras pegadas ("#CiudadJuárez" queda como "Ciudad Juárez"), para que 03 encuentre el lugar;
   - también cambia por "[nombre]" lo que sigue a una pista ("identificado como Juan Pérez, de 23 años" queda como "identificado como [nombre], de 23 años") y quita las iniciales ("J.A.M.R.");
   - `quitar_nombres()` usa udpipe (el modelo de 08): cada palabra que udpipe marca como nombre propio (PROPN) se cambia por "[nombre]". Se dejan los lugares del catálogo del INEGI, las instituciones, los colectivos, los meses y los días, y las palabras que en otros posts salen como palabra común (para no borrar "Hallan" al inicio de una oración).
   - En el piloto se revisaron los 22 posts. Ningún nombre de persona quedó; a veces también se borra el nombre de una colonia o un predio, que el proyecto no usa.
8. Formato de 01b. Mismas columnas que las notas de WordPress. El post completo va en `titulo` (es corto, como un encabezado) y se agregan `fuente = "x"`, `cuenta`, `tipo_fuente`, `cve_cobertura` y `fecha_hora`. Guarda `data/raw/notas/notas_x_<inicio>_a_<fin>.csv` y agrega una fila a `data/raw/x/bitacora_descargas.csv` con llamadas, posts y costo.
9. Revisión. Imprime:
   - posts guardados, fichas descartadas y nombres cambiados;
   - posts por tipo de fuente, estado y cuenta;
   - NA por columna y una muestra de 5 sin texto.

#### Piloto (19 de noviembre de 2026)

- Corrida: 16 cuentas (12 medios de estados con poca información, 2 comisiones de búsqueda, Milenio y la Fiscalía de Chihuahua), octubre de 2026.
- Resultado: 5 llamadas y 23 posts leídos, de los que se guardaron 22, por USD 0.004.
- En el flujo:
  - 20 posts pasaron el filtro de 02 y 17 cuentan un hallazgo;
  - 18 tienen estado y 10 municipio;
  - salieron 9 hallazgos `solo_x`, en Tlaxcala, Tabasco, Hidalgo y Jalisco, entre otros.
- Estimación que se aprobó antes de la descarga completa: entre 3,000 y 10,000 posts, entre USD 0.5 y 1.5.

#### Descarga completa (20 de noviembre de 2026)

- Corrida: 98 cuentas, de enero de 2024 al 20 de noviembre de 2026, en 8 bloques × 35 meses, con un tope de 10,000 posts.
- Resultado: 665 llamadas y 4,508 posts guardados, por USD 0.72. Queda en `bitacora_descargas.csv`.
- Cuentas que dieron posts: 66 de las 98.
  - Los que más aportaron: Milenio (486), El Universal (298), Zona Franca (273), Diario Cambio (219) y La Silla Rota (215).
  - Las instituciones dieron pocos (50 de Sonora, casi ninguno de fiscalías), porque casi nunca usan estas palabras.
- Privacidad, corrección del mismo día. Al revisar vimos que los nombres de pila que también son parte de un lugar (Juan, María, José…) se quedaban junto a "[nombre]" ("Juan [nombre]"), y que "José García" pasaba porque García también es municipio. Agregamos dos reglas a 01d:
  - una palabra con mayúscula pegada antes de "[nombre]" que no sea artículo, institución, estado ni palabra común también se cambia;
  - `quitar_nombre_completo()` cambia toda secuencia que empiece con un nombre de pila común (`nombres_pila`) y no sea el nombre completo de un lugar del INEGI. "Miguel Hidalgo" y "José María Morelos" se respetan.

  Estas reglas se aplicaron una sola vez a los posts ya bajados, sin volver a pagar la descarga. Al final, de 219 secuencias que empiezan con un nombre de pila, las 219 son lugares del INEGI. El riesgo que queda es un nombre de persona que no empiece con un nombre de pila de la lista y que udpipe no marque como nombre propio.

### 01e_borrados_x.R

Revisa que los posts de X guardados sigan existiendo y quita los que ya no. Si alguien borra un post, o su cuenta se vuelve privada o suspendida, el proyecto no debe conservarlo.

1. Lee los ids de todos los `notas_x_*.csv`, como texto.
2. Los pregunta de 50 en 50 con `GET /twitter/tweets?tweet_ids=...` de twitterapi.io. La API solo regresa los posts que siguen existiendo; `ids_que_existen()` reintenta con espera creciente si hay error 429 o 5xx.
3. Borrados = revisados menos los que regresaron (`setdiff()`). Si una llamada falla, sus ids no se marcan como borrados, porque podría ser una falla de la API.
4. Reescribe cada `notas_x_*.csv` sin los borrados. Es la **única excepción** a la regla de no sobrescribir `data/raw`: guardar un post que su autor borró va contra la privacidad y contra las reglas de uso de X.
5. Agrega los ids quitados a `data/raw/x/ids_borrados.csv` con la fecha de revisión, sin texto. No se sube a GitHub.
6. Revisión: revisados, borrados, sin revisar por fallas y costo aproximado. En la prueba revisó los 22 posts del piloto, no había borrados y costó USD 0.003.

Costo: unos USD 0.15 por cada 1,000 posts guardados, cada mes. Con 5,000 posts guardados son unos USD 0.75 al mes.

El 24 de noviembre de 2026 revisó los 4,508 posts guardados: no había ninguno borrado. Costó USD 0.69 y tardó media hora (unos 22 segundos por cada llamada de 50 posts).

### 01f_privacidad_x.R

Segunda revisión de privacidad de los posts de X, con Claude Sonnet 5.5 (24 de noviembre de 2026). 01d ya cambia los nombres por "[nombre]" con regex y udpipe y descarta las fichas; este script atrapa lo que se le escapó. Es una revisión que íbamos a hacer a mano.

1. Parámetros: modelo (`claude-sonnet-5-5`), versión de las instrucciones, precios y archivos. La llave `ANTHROPIC_API_KEY` se lee de `.Renviron`; sin llave el script no hace nada.
2. Lee todos los `notas_x_*.csv` y se queda con los posts que no se han revisado (por id, en `revision_privacidad_x.csv`).
3. Manda cada post en un lote con `batch_chat_structured()` de ellmer (Batch API: 50% más barato). Claude contesta en JSON:
   - `nombres`: los nombres de personas que quedaron en el texto;
   - `es_ficha`: si es una ficha de búsqueda.
4. Corrige los archivos de `data/raw/notas`:
   - quita las fichas;
   - `tapar_nombres()` cambia cada nombre por "[nombre]" con `fixed()`, que busca el nombre tal cual, sin regex.

   Es la **segunda excepción** a no modificar raw (la primera es 01e) y aplica la misma regla de 01d. Los nombres solo existen en memoria: no se guardan ni se imprimen.
5. Guarda en `data/processed/revision_privacidad_x.csv`, sin texto ni nombres: el id, si tenía nombre, si era ficha y qué se hizo. Anota el gasto en `bitacora_claude.csv`.
6. Revisión: posts por acción, NA y una muestra de 5.

Resultado del 24 de noviembre de 2026, sobre 4,515 posts:
- 108 tenían un nombre que se le escapó a 01d, y se tapó;
- 1 era una ficha, y se quitó;
- 4,406 no cambiaron.

Costó USD 0.83. Antes de correrlo guardamos un respaldo de los archivos en una carpeta temporal. Cada mes solo revisa los posts nuevos (unos centavos).

### 02_limpieza.R

Junta todas las notas que bajó 01b, les quita el HTML y se queda solo con las que de verdad hablan de fosas o restos. Deja el texto listo para que 03 lo lea con regex.

1. Parámetros arriba del script: las rutas con `here()`, los bloques de HTML que hay que quitar, la tabla de entidades HTML, la tabla de acentos y los términos de relevancia.
2. `leer_notas()` lee un archivo con `read_csv()`, todo como texto y la fecha como fecha. `list.files()` encuentra todos los `notas_wp_*.csv`; `lapply()` los lee y `do.call(rbind, ...)` los apila.
3. Quita duplicados: si 01b corrió varias veces, la misma nota (mismo medio + id) viene en varios archivos. `arrange(desc(archivo))` pone primero el archivo más nuevo y `distinct()` se queda con esa versión.
4. `limpiar_html()` limpia título, extracto y contenido en cinco pasos:
   - Quita con `str_remove_all()` los bloques que no son la nota: código (`<script>`), publicaciones de redes sociales incrustadas (suelen ser fichas de búsqueda) y titulares de otras notas que el sitio pega ("Lee también", "Más notas sobre…", "Contenidos relacionados"). Si se quedaran, 03 sacaría el estado y las cifras de otro hallazgo.
   - Cambia las etiquetas `<...>` por un espacio, para no pegar palabras.
   - Quita las direcciones web, que pueden traer el nombre de una víctima.
   - Traduce las entidades (`&amp;` pasa a `&` y `&#8220;` a `“`) con `fixed()`.
   - Quita los espacios sobrantes con `str_squish()`.
5. Arma `texto` = título + extracto + contenido, y `texto_min` = el mismo texto con `str_to_lower()` y sin acentos, para que las regex encuentren igual "Fosa" que "fosa". La ñ se queda.
6. Filtro de relevancia: `str_detect()` busca "fosa(s)", "restos humanos", "osamenta", "crematorio" o "exterminio" en `texto_min`. `fosas?\\b` atrapa "narcofosas" pero no "glifosato".
7. Guarda `data/processed/notas.csv` e imprime la revisión: cuántas notas hay en cada etapa, cuántas se descartaron por medio, notas por medio y año, NA por columna, controles de limpieza y una muestra de 5 notas. La muestra no enseña título, texto ni liga porque pueden traer nombres. De 2,282 notas quedan 1,925.
8. X (noviembre de 2026):
   - Archivos: también lee `notas_x_*.csv` (patrón `^notas_(wp|x)_.*\\.csv$`). `leer_notas()` agrega a las notas de WordPress las columnas que no traen (`fuente = "wordpress"`, `tipo_fuente = "medio"`…) para que `rbind()` pueda unir todo.
   - Vacíos: `coalesce(x, "")` evita que `paste()` escriba "NA" en los posts, que no traen extracto ni contenido.
   - Filtro: los posts de X también pasan con "hallazgo de cuerpos" o "punto(s) de inhumación". Estos términos no se aplican a WordPress porque agregarían 4 notas y cambiarían los resultados.
   - Para reproducir lo de antes: `INCLUIR_X = "FALSE"` (variable de entorno) lee solo WordPress. Así comprobamos que todo sale idéntico en las columnas de siempre.

### 03_extraccion.R

Saca con regex los datos de cada hallazgo: dónde, cuándo, cuántas fosas y cuerpos, y qué tipo de sitio. Usa el catálogo del INEGI de 01c.

1. Parámetros arriba del script, todos en tablas que se pueden editar:
   - la tabla `estados` con la regex de cada estado (incluye gentilicios como "sinaloense" y casos especiales);
   - el estado que cubre cada medio estatal;
   - los alias de municipios ("ciudad juarez", "los mochis", "cancun");
   - la lista de municipios cuyo nombre es una palabra común o un apellido ("centro", "tala", "garcia");
   - los verbos de hallazgo, los meses, los números escritos con letra, las palabras de cifras acumuladas y los topes de credibilidad (150 fosas y 300 cuerpos).
2. Prepara los nombres de municipios igual que `texto_min`: minúsculas, sin acentos y sin "Heroica". Si un municipio se llama igual que su estado (Chihuahua, Durango, Zacatecas), solo cuenta "ciudad de…" o "municipio de…".
3. Estado. Primero borra "Cártel de Sinaloa" y "Cártel Jalisco Nueva Generación", porque no dicen dónde fue el hallazgo. Después cuenta las menciones de:
   - cada estado: `contar_estado()` con `lapply()` + `do.call(rbind, ...)`;
   - cada ciudad grande con nombre único: `cross_join()` + un filtro rápido con `fixed()`.

   Gana el estado con más menciones. El estado del medio suma 0.5, así que solo desempata y es el que queda si la nota no menciona ninguno.
4. Municipio. Cruza cada nota con los municipios de su estado (`inner_join()` por `cve_ent`) y cuenta cuántas veces aparece cada nombre con bordes de palabra (`\\b`). Gana el más mencionado; si empatan, el que aparece primero.
5. Fecha y cifras. Un `for` recorre las notas, y en cada una:
   - `oraciones_hallazgo()` corta el texto en oraciones con `str_split()` y se queda con las que tienen verbo de hallazgo;
   - `buscar_fecha()` busca "12 de marzo" con `str_match()` y la acepta solo si no es posterior a la nota ni de más de 90 días antes;
   - `buscar_numero()` toma el primer número antes de "fosas" o "cuerpos". Descarta años, "miles" y oraciones de cifras acumuladas.

   Si no hay fecha, se usa la de publicación (`fecha_tipo`). Una cifra arriba del tope se deja vacía: casi siempre es nacional.
6. Tipo de sitio y si cuenta un hallazgo. `case_when()` aplica reglas en orden:
   - campo de exterminio o crematorio, si está en el título o se menciona dos veces o más;
   - si no, fosa; si no, restos en superficie; si no, otro.

   `menciona_hallazgo` es TRUE si el título y el primer párrafo tienen un verbo de hallazgo y una palabra de sitio.
7. Guarda `notas_extraidas.csv` e imprime la revisión y la validación contra las 21 filas de la base con la misma liga:
   - estado 21 de 21, municipio 21 de 21 y tipo de sitio 21 de 21;
   - fosas 12, cuerpos 7 y fecha a 3 días o menos 9.

   Las cifras fallan sobre todo en reportajes largos que cuentan varios hallazgos en una nota.
8. X (noviembre de 2026):
   - Estado de cobertura: para los posts de X, el estado que cubre la cuenta sale de `cve_cobertura` (de `cuentas_x.csv`, por clave) y se suma a la tabla `cobertura_medios`. Igual que con los medios estatales, solo vale 0.5: desempata o decide si el post no menciona ningún estado.
   - Fecha: si el post no trae fecha del hallazgo, se usa la del post, que es exacta.
   - Columnas nuevas: pasa `fuente`, `tipo_fuente` y `cuenta` a 04.
   - Revisión: ahora también imprime los conteos por fuente. En el piloto, 18 de 20 posts tienen estado y 10 tienen municipio.

### 04_clasificacion.R

El modelo de texto del reto. Clasifica quién encontró cada sitio y qué hizo la autoridad con dos modelos (A y B), y entrena un tercero, supervisado, para la pregunta "¿lo encontró un colectivo?" (C). Guarda las respuestas de los tres sobre el conjunto de prueba.

1. Parámetros arriba del script:
   - si se usa el LLM y qué modelo (`gemma3:4b`, unos 3 GB);
   - cuántas notas nuevas clasifica por corrida (50) y cuántas palabras lee (250);
   - qué modelo va en la columna final;
   - las categorías permitidas del diccionario;
   - para el modelo C: la proporción de entrenamiento (0.7), el número de pliegues (5) y la semilla (2026).

   tidymodels se carga antes que stringr. Si no, la función `fixed()` de recipes tapa a la de stringr y las regex fallan con "argumento index ausente".
2. Modelo A (regex). Usa grupos de palabras: colectivos, autoridades, vecinos y verbos de hallazgo.
   - `cerca()` arma una regex que pide una palabra de cada grupo a 80 caracteres o menos, sin un punto en medio. Por ejemplo, "el colectivo sabuesos localizó".
   - `clasificar_regex()` usa `case_when()` en orden:
     - quién: conjunto (colectivo y autoridad con palabras de coordinación), colectivo, ciudadano, autoridad o no especificado;
     - respuesta: minimizó, amenazas, no acudió, retraso, colectivo solo, acudió o no especificado.
3. Modelo B (LLM). `clasificar_llm()` usa `chat_ollama()` de ellmer con las definiciones del diccionario como instrucciones. Pide la respuesta como JSON con `type_object()` + `type_enum()`, así que solo puede contestar categorías permitidas.
   - Corre en esta computadora con Ollama: no hace falta llave y el texto no sale de la máquina.
   - Si Ollama no responde, el script sigue solo con A.
   - `think = FALSE` apaga el "razonamiento" del modelo, que lo hacía mucho más lento.
4. Conjunto de prueba. La base no trae clave de municipio, así que se busca el nombre en el catálogo del INEGI dentro del mismo estado (la única vez que se usa un nombre para obtener una clave). Hay tres tipos de texto:
   - `nota_completa`: 21 filas con la misma liga en la base y en las notas;
   - `mismo_hallazgo`: 123 notas de otros medios sobre un hallazgo de la base, en el mismo municipio y a 3 días o menos. Es una etiqueta aproximada;
   - `cita`: las 262 frases de la base, solo con el modelo A. Tienen una mediana de 10 palabras y solo 10 nombran a un colectivo, así que casi nunca dicen quién encontró.
5. Qué clasifica el LLM. Tarda unos 6 segundos por nota en esta computadora. Por eso:
   - primero clasifica las notas de prueba y luego hasta 50 notas nuevas que cuentan un hallazgo;
   - reutiliza lo que ya clasificó en corridas anteriores con el mismo modelo (la columna `modelo_b` dice qué modelo dio cada respuesta) y guarda su avance cada 10 notas (`i %% 10 == 0`). Cada mes solo clasifica lo nuevo. Si se cambia de modelo, todo se vuelve a clasificar, para no comparar respuestas de modelos distintos.
6. Modelo C (supervisado, con tidymodels). Sigue las sesiones 14, 15 y 19 de la clase.
   - Etiquetas: se juntan las notas `nota_completa` y `mismo_hallazgo` (140 distintas) con su texto. La respuesta es `colectivo` = "si" si quien encontró fue un colectivo o un colectivo con autoridad, y "no" en otro caso.
   - Separación por hallazgo: `group_initial_split(group = id_base, prop = 0.7)` deja 99 notas para entrenar y 41 para probar. Todas las notas de un mismo hallazgo de la base caen del mismo lado. Con una separación al azar, el modelo "veía" en el entrenamiento otra nota del mismo hallazgo y sacaba 93% en la prueba, una cifra inflada.
   - Receta (`recipe()`), en este orden:
     - `step_mutate()` pasa a minúsculas y quita números, acentos y puntuación;
     - `step_tokenize()` separa en palabras;
     - `step_stopwords()` quita las stopwords de `tm` (sin acentos, igual que el texto) y los días de la semana y los meses;
     - `step_stem()` deja la raíz ("encontraron" queda como "encontr");
     - un segundo `step_stopwords(keep = TRUE)` deja solo las raíces de palabras que udpipe reconoció como sustantivo, adjetivo o verbo en 08 (`notas_lemas.csv`). Así salen los nombres propios, como "juan". Si 08 no se ha corrido, este paso no se hace;
     - `step_tokenfilter()` se queda con las 500 palabras más frecuentes que salen al menos 3 veces;
     - `step_tfidf()` convierte cada nota en 500 columnas de TF-IDF;
     - `step_downsample()` (themis) balancea las clases, porque 79% de las notas son "si". Sin balanceo, el modelo decía "si" al 88% de las notas.
   - Modelo: `logistic_reg(penalty = 0.01, mixture = 0.5)` con glmnet. La penalización evita que 500 columnas con 99 notas se aprendan de memoria. `workflow()` junta la receta y el modelo, y `fit()` lo entrena.
   - Validación cruzada: `group_vfold_cv(group = id_base, v = 5)` + `fit_resamples()` entrena y prueba 5 veces y promedia exactitud, exactitud balanceada, AUC, sensibilidad y especificidad. Se guarda en `modelo_c_validacion_cruzada.csv` con la línea base de un modelo que dice siempre "sí".
   - Comparación: `augment()` agrega la probabilidad y la clase de C a las 41 notas de prueba, junto con lo que dijeron A y B en la misma pregunta sí/no. Se guarda en `prueba_modelo_c.csv`.
   - Todas las notas: al final se reentrena con las 140 notas y se predice la probabilidad para las 1,925. Quedan las columnas `prob_colectivo_c` y `colectivo_c` en `notas_clasificadas.csv`.
7. Columna final. `guardar_notas()` agrega la clasificación final con `coalesce()`: la del LLM si existe; si no, la de A. Guarda `notas_clasificadas.csv`. También guarda `prueba_modelo.csv` con la etiqueta real y la de cada modelo, sin texto.
8. Revisión. Imprime:
   - conteos por categoría, NA y una muestra de 5 notas;
   - la exactitud rápida de A y B;
   - la matriz de confusión de C (`conf_mat()`), la exactitud de A, B y C en las mismas notas, y la validación cruzada.

   La precisión y el recall van en 07.
9. X (noviembre de 2026):
   - Clasificación: los modelos no cambian. A, B y C clasifican los posts igual que las notas.
   - Prueba y modelo C: con `usar_x_en_prueba <- FALSE`, los posts no entran al conjunto de prueba ni al entrenamiento de C, así que las métricas y los modelos quedan idénticos (mismo md5). La revisión dice cuántos ejemplos etiquetados agregaría X: 3 en el piloto.
   - Error corregido: se escribe `stringr::fixed()` porque, cuando 00 corre 02 y 03 antes en la misma sesión, la función `fixed()` de recipes tapaba a la de stringr y 04 tronaba.
   - Prueba aparte con posts de X (`texto_usado = "x_mismo_hallazgo"`):
     - Son 294 posts de X del mismo hallazgo que la base, con la misma regla de 3 días.
     - Salen en filas propias de `prueba_modelo.csv`; las métricas de siempre no cambian.
     - El modelo C se evalúa solo en los 46 posts de hallazgos que quedaron en la parte de prueba de la partición, para que nunca haya visto ese hallazgo al entrenar. Esas predicciones se guardan en `prueba_modelo_c_x.csv`.
     - El LLM (B) clasifica primero estos posts cuando hay memoria y Ollama está prendido. El 20 de noviembre de 2026 no se pudo al principio por memoria (2.8 GB libres; gemma3:4b necesita unos 3.3 GB).
   - Ollama desinstalado: al intentarlo otra vez, con memoria suficiente, las 346 llamadas fallaron en silencio. Ollama se había desinstalado el 10 de noviembre: quedaban `ollama.exe` y el modelo, pero no `llama-server.exe`. Lo reinstalamos con el instalador oficial (firma válida de Ollama Inc.) y volvimos a correr 04.
   - Para que no vuelva a pasar en silencio:
     - `clasificar_llm()` ahora escribe el error del LLM;
     - si las primeras 5 notas fallan, 04 avisa ("OJO: el LLM no respondió…") y sigue sin B.
     - Para probar Ollama a mano: `ollama run gemma3:4b "hola"`.

#### Resultado A contra B (8 de noviembre de 2026)

Primero usamos `gemma4:e4b`, que ocupa cerca de 10 GB de memoria, y la computadora se quedó sin memoria. Lo cambiamos por `gemma3:4b` (3 GB, unos 6 a 10 segundos por nota), que clasificó 188 de 190 notas.

| Prueba | Variable | A (regex) | B (LLM) |
| --- | --- | --- | --- |
| Misma nota que la base (21) | Quién encontró | 52% | 67% |
| Misma nota que la base (21) | Respuesta de la autoridad | 52% | 62% |
| Otra nota del mismo hallazgo (123) | Quién encontró | 53% | 49% |
| Otra nota del mismo hallazgo (123) | Respuesta de la autoridad | 50% | 57% |

Se quedó el modelo A (`modelo_final <- "A"`):

- B acierta más en la respuesta de la autoridad, pero por la categoría más común: pone "acudió y procesó" casi siempre.
- B falla en las respuestas negativas, que son justo las que importan. Encuentra 1 de 26 casos de "minimizó o negó" (A encuentra 8) y marca "no acudió" 17 veces sin que hubiera ninguno.
- En quién encontró, B pone "colectivo" casi siempre. Casi nunca reconoce "autoridad" (1 de 20) y nunca "conjunto".
- A cubre las 1,925 notas. B solo las que alcanzó a clasificar.

#### Resultado del modelo C (1 de diciembre de 2026)

Pregunta sí/no "¿lo encontró un colectivo?". Prueba en 41 notas, 32 de ellas de colectivos. Desde el 1 de diciembre de 2026 el vocabulario de C ya no trae días, meses ni nombres propios (antes "miercol" y "juan" estaban entre las raíces con más peso). Con el vocabulario anterior, C sacaba 0.72 de exactitud balanceada y 0.82 de AUC en la prueba:

| Modelo | Exactitud | Exactitud balanceada | Sensibilidad | Especificidad | Precisión | AUC |
| --- | --- | --- | --- | --- | --- | --- |
| A (regex) | 0.68 | 0.72 | 0.66 | 0.78 | 0.91 | - |
| B (LLM, 41 notas desde el 20/11) | 0.68 | 0.56 | 0.78 | 0.33 | 0.81 | - |
| C (regresión logística) | 0.68 | 0.56 | 0.78 | 0.33 | 0.81 | 0.65 |

En la validación cruzada (5 pliegues por hallazgo), C saca:

| Métrica | C | Si dijera siempre "sí" |
| --- | --- | --- |
| Exactitud | 0.761 (± 0.042) | 0.786 |
| Exactitud balanceada | 0.689 (± 0.082) | 0.5 |
| AUC | 0.679 (± 0.169) | 0.5 |
| Sensibilidad | 0.791 | 1 |
| Especificidad | 0.588 (± 0.167) | 0 |

Cómo leer estos resultados:

- C ordena las notas un poco mejor que el azar (AUC de 0.68 en la validación cruzada y 0.65 en la prueba), pero no acierta más que decir siempre "sí". Por eso lo presentamos como un resultado negativo. En la prueba queda abajo de A en exactitud balanceada (0.56 contra 0.72) y saca lo mismo que B.
- Su exactitud no le gana a decir siempre "sí", porque casi todas las notas etiquetadas son de colectivos. Por eso la métrica que importa es la exactitud balanceada.
- Hay mucha variación entre pliegues: el error estándar del AUC y el de la especificidad son de 0.17. Con pocas notas, la suerte pesa.
- Con el vocabulario anterior, la exactitud y el AUC de la validación cruzada salían iguales (0.757) por coincidencia: los 5 pliegues tenían valores distintos y sus promedios coincidían en tres decimales.
- El balanceo con *downsampling* toma notas al azar, así que otra semilla da resultados algo distintos.
- La mayoría de las etiquetas son aproximadas (`mismo_hallazgo`).
- C solo contesta sí/no, mientras que A da las cinco categorías de quién y las siete de la respuesta de la autoridad. Por eso la columna final sigue siendo A. C queda como comparación y como base para cuando haya más notas etiquetadas.
- C marca como de colectivo 551 de las 864 notas que cuentan un hallazgo.

#### Peso de cada palabra y `USAR_LLM` (20 de noviembre de 2026)

Son dos cambios que no mueven ningún resultado:

1. Después de entrenar el modelo C final, `tidy(ajuste_final_c)` saca el coeficiente de cada raíz de palabra. glmnet modela el segundo nivel de la variable ("no"), así que se le cambia el signo: positivo sube la probabilidad de colectivo. Se guarda en `outputs/modelo_c_coeficientes.csv` y la revisión imprime las 8 de cada lado. Con el vocabulario del 1 de diciembre de 2026 son 92 raíces con peso distinto de cero.
   - Suben: "busc" (buscar, buscadora), "colect" (colectivo) y "anonim" (denuncia anónima).
   - Bajan: "forens" (forense), "cuerp" (cuerpo) y "federal", de notas donde la autoridad lleva el caso.
   - También salen raíces sin relación con el tema, como "gran", "parec" o "segund". Es señal de que, con unas 140 notas, el modelo aprende detalles de su conjunto de entrenamiento.
2. `usar_llm` se lee de la variable de entorno `USAR_LLM` (por defecto `TRUE`). Con `USAR_LLM=FALSE` el script corre sin llamar al LLM y reutiliza las respuestas guardadas.

Así lo corrimos esta vez. Los cinco archivos de 04 (`notas_clasificadas.csv`, `prueba_modelo.csv`, `prueba_modelo_c.csv`, `prueba_modelo_c_x.csv` y `modelo_c_validacion_cruzada.csv`) salieron idénticos byte por byte (md5).

#### El modelo D pasa a ser la columna final (24 de noviembre de 2026)

1. Parámetros nuevos:
   - `modelo_final <- "D"`;
   - `archivo_claude`: las respuestas de 04b;
   - `version_claude <- "v1"`.
2. Después del modelo A, se unen por medio e id las respuestas de D: quién, respuesta, si cuenta un hallazgo, fosas, cuerpos, si la cifra es acumulada y fecha. Pasan a `notas_clasificadas.csv` para que 05 las use.
3. `guardar_notas()` ahora acepta "A", "B" o "D":
   - con "D", `quien_encontro` y `respuesta_autoridad` son las de D;
   - donde D no tiene respuesta, se usan las de A (`coalesce()`);
   - `modelo_usado` dice cuál se usó en cada nota.
4. Por qué D: la regla se fijó antes de correrlo. D reemplaza a A solo si le gana en quién encontró, en la respuesta de la autoridad y en las respuestas negativas. Le ganó en las tres en número de aciertos, pero con pruebas estadísticas (30 de noviembre de 2026, retro del profesor) la ventaja es clara solo en la respuesta (McNemar p = 0.012); en quién encontró va en la misma dirección sin ser significativa (p = 0.089) (ver 04b y 07).

### 04b_modelo_claude.R

Modelo D: Claude Sonnet 5.5 (`claude-sonnet-5-5`, API de Anthropic) lee cada nota o post y contesta en JSON. Usa ellmer, igual que el modelo B, pero con `chat_anthropic()` en lugar de `chat_ollama()`. Va antes de 04 en la corrida mensual: lee la salida de 03, y 04 junta sus respuestas.

1. Parámetros:
   - modo (`CLAUDE_MODO`): `piloto` (20 textos), `prueba` (los textos con etiqueta a mano) o `todo` (además, todas las notas y posts que cuentan un hallazgo);
   - esfuerzo de razonamiento (`low`);
   - versión de las instrucciones (`v1`);
   - precios de Sonnet 5.5: USD 2 por millón de tokens de entrada y 10 de salida; el lote cobra la mitad;
   - archivos.
2. Instrucciones (el "system prompt", igual en todas las llamadas). Repiten las definiciones del diccionario y del modelo B, más estas reglas:
   - contestar solo con lo que dice el texto;
   - si hay varias respuestas de la autoridad, la más grave;
   - las cifras, solo si el texto las dice;
   - la fecha, en AAAA-MM-DD.
3. Forma de la respuesta con `type_object()`. Los campos de cifras y fecha llevan `required = FALSE`, para que el modelo los deje vacíos si el texto no los dice:
   - `cuenta_hallazgo` (sí o no);
   - `quien_encontro` y `respuesta_autoridad` (las categorías del diccionario);
   - `num_fosas`, `num_cuerpos`, `cifra_acumulada` y `fecha_hallazgo`.
4. Funciones:
   - `costo_usd()` calcula el costo;
   - `armar_prompts()` arma el texto de cada nota (fecha de publicación, si es nota o post, y el texto completo, sin cortar);
   - `limpiar_fecha()` deja solo fechas AAAA-MM-DD. La regex `^\d{4}-\d{2}-\d{2}$` atrapa "2025-03-07" y no atrapa "7 de marzo".
5. Elige los textos según el modo y quita los que ya tienen respuesta con la misma versión. Así es idempotente: no paga dos veces por el mismo texto.
6. Manda los textos:
   - el piloto, con `parallel_chat_structured()` (varias llamadas a la vez, respuesta inmediata);
   - "prueba" y "todo", con `batch_chat_structured()` (Batch API). El lote guarda su estado en un JSON: si se corta (por ejemplo, sin internet), se vuelve a correr el script y recoge los resultados sin pagar de nuevo.
7. Guarda `data/processed/notas_claude.csv` (solo categorías, números y fechas, nunca texto ni nombres) y agrega una fila a `data/processed/bitacora_claude.csv`. Las respuestas que fallan no se guardan y se reintentan en la siguiente corrida.
8. Revisión: textos con respuesta, NA, una muestra de 5 sin texto, gasto, tokens por texto y acierto rápido contra la etiqueta a mano, junto a A y B.

Corridas del 24 de noviembre de 2026:

| Corrida | Textos | Costo | Tokens por texto |
| --- | --- | --- | --- |
| Piloto (uno por uno) | 20 | USD 0.09 | 1,802 de entrada, 88 de salida |
| Prueba (lote) | 414 | USD 0.42 | 651, 74 |
| Todo (lote) | 3,508 | USD 2.62 | 425, 64 |

En total, 3,942 textos con respuesta por USD 3.13. Cada lote tardó entre 7 y 9 minutos.

#### Evaluación

La hace 07, y la regla se fijó antes de correrlo:

| Prueba | Quién: A / B / D | Respuesta: A / B / D | Negativas encontradas: A / B / D |
| --- | --- | --- | --- |
| Misma nota que la base (21) | 52% / 67% / 81% | 52% / 62% / 67% | 0 / 0 / 2 de 4 |
| Otra nota del mismo hallazgo (123) | 53% / 49% / 61% | 50% / 57% / 63% | 8 / 5 / 12 de 31 (D con 80% de precisión) |
| Posts de X (294) | 39% / 46% / 52% | 12% / 65% / 33% | 1 / 7 / 8 de 53 |

- En la pregunta sí/no "¿colectivo?" (41 notas), D saca 0.84 de exactitud balanceada, contra 0.72 de A y 0.56 de B y C.
- En la respuesta de los posts de X, B parece ganar solo porque casi siempre dice "acudió y procesó", que coincide con la etiqueta heredada del hallazgo. D contesta "no lo dice" cuando el post no lo dice, que es lo correcto, pero la prueba se lo cuenta como error porque la etiqueta es del hallazgo y no del post.
- De los 3,942 textos, D dice que el 13% de las notas y el 15% de los posts no reportan un hallazgo concreto (opinión, aniversarios, cifras generales). 05 los quita.

#### Modelo E: Claude Opus 5.5 (30 de noviembre de 2026)

La retroalimentación del 30 de noviembre pidió correr el modelo con Opus 5.5, con un tope de USD 30. Lo hicimos como un modelo nuevo, E, para compararlo con D sin perder lo que ya teníamos.

Cambios en 04b:

1. `CLAUDE_MODELO` elige el modelo: `D` (Sonnet 5.5, por omisión) o `E` (Opus 5.5). Una tabla `modelos_claude` (con `tribble()`) guarda para cada uno su nombre en la API, sus precios (Opus: USD 4 por millón de tokens de entrada y 20 de salida, el doble que Sonnet) y su archivo de salida (`notas_claude.csv` o `notas_opus.csv`).
2. Las columnas de respuesta llevan la letra del modelo: `rename_with()` cambia `quien` por `quien_d` o `quien_e`. El archivo del lote también lleva la letra, para que los lotes de D y E no se mezclen.
3. Tope de gasto, antes de mandar nada:
   - suma lo que ya gastó ese modelo en la bitácora;
   - calcula lo que costaría la corrida con los tokens por texto de sus corridas anteriores, más 20% de margen;
   - si con eso pasa de `tope_usd` (USD 30, o lo que diga `CLAUDE_TOPE_USD`), se detiene sin mandar nada;
   - sin corridas anteriores de ese modelo solo deja correr el piloto, que sirve para medir.
4. La revisión del final le quita la letra a las columnas, así el mismo código sirve para D y para E.

Mismas instrucciones (`v1`), mismo texto y mismo esfuerzo (`low`) que D, para que la única diferencia sea el modelo. Corridas:

| Corrida | Textos | Costo | Tokens por texto |
| --- | --- | --- | --- |
| Piloto (uno por uno) | 20 | USD 0.18 | 1,802 de entrada, 87 de salida |
| Prueba (lote) | 414 | USD 0.88 | 651, 83 |
| Todo (lote) | 3,508 | USD 5.60 | 425, 75 |

En total, 3,942 textos por USD 6.67, de un tope de 30. Cada lote tardó entre 6 y 10 minutos. Con esto, todo lo gastado en Claude en el proyecto suma USD 11.66.

Resultados (la misma regla que D: reemplazarlo solo si le gana en quién, en respuesta y en las negativas):

| Prueba | Quién: D / E | Respuesta: D / E | Negativas: D / E |
| --- | --- | --- | --- |
| Misma nota que la base (21) | 81% / 90% | 67% / 67% | 2 / 2 de 4 |
| Otra nota del mismo hallazgo (123) | 61% / 64% | 63% / 63% | 12 / 13 de 31 (precisión 80% / 87%) |
| Posts de X (294) | 52% / 49% | 33% / 37% | 8 / 6 de 53 |

- En la pregunta sí/no "¿colectivo?" (41 notas), E saca 0.78 de exactitud balanceada, contra 0.84 de D.
- En fosas, E acierta más en las notas con la misma liga que la base (11 de 13, contra 9 de D). En las demás cifras empatan.
- E empató en la respuesta de la autoridad, así que no cumplió la regla. Las diferencias en quién y en negativas son de 1 a 4 notas, y E cuesta el doble. La columna final sigue siendo D.
- D y E coinciden en el 92% de los textos en quién encontró el sitio, en el 89% en la respuesta y en el 94% en si cuentan un hallazgo. E dice "no lo dice" un poco más seguido. Nos sirve como segunda opinión: las cifras del reporte no dependen de qué modelo grande usemos.
- E no entra a la corrida mensual (00). Para volver a correrlo: `Sys.setenv(CLAUDE_MODELO = "E", CLAUDE_MODO = "todo")` y `source("scripts/04b_modelo_claude.R")`; solo manda lo nuevo.

### 04c_ml_clasico.R

Los modelos clásicos de machine learning de la sesión 20, con la misma pregunta que el modelo C: ¿lo encontró un colectivo, sí o no? No es parte de la corrida mensual; se corre después de 04 y antes de 07.

- Y: `colectivo` (sí o no), sacada de la etiqueta hecha a mano de la base.
- X: el TF-IDF de las 500 raíces de palabra más frecuentes de la nota, con la misma receta que C.

1. Carga las notas con etiqueta (`prueba_modelo.csv`, las de "misma nota" y "mismo hallazgo"), les pega su texto (`notas_extraidas.csv`) y convierte `colectivo` en factor con "si" primero. Hay 140 notas: 110 de colectivo (79%) y 30 que no.
2. Partición: la prueba son exactamente las 41 notas de prueba del modelo C (`prueba_modelo_c.csv`), para comparar todos en las mismas notas. Las demás notas de esos hallazgos no entran al entrenamiento (`stopifnot()` lo comprueba). Quedan 99 notas para entrenar.
3. Receta: la de C (minúsculas, sin números, acentos ni puntuación, tokenizar, stopwords, raíces, 500 raíces más frecuentes, TF-IDF) y `step_downsample(seed = semilla)` para balancear. La semilla va dentro del paso: sin ella, cada corrida quitaba otras notas y los resultados cambiaban.
4. Cuatro modelos, cada uno con sus hiperparámetros a tunear:
   - árbol de decisión (`rpart`): `cost_complexity` y `tree_depth`;
   - random forest (`ranger`, 500 árboles): `mtry` y `min_n`. Es un ensamble por bagging: muchos árboles con muestras al azar que votan;
   - XGBoost (500 árboles): `tree_depth`, `learn_rate` y `loss_reduction`. Es un ensamble por boosting: cada árbol corrige los errores de los anteriores;
   - regresión logística regularizada (`glmnet`): `penalty` y `mixture`. Es la familia de C, pero tuneada.
5. Validación cruzada de 5 pliegues agrupados por hallazgo (`group_vfold_cv`), solo con las notas de entrenamiento, y `control_stack_grid()` para guardar las predicciones de cada pliegue.
6. `lapply()` corre `tune_grid()` con 6 candidatos por modelo y `select_best()` elige el de mejor AUC. Guarda `outputs/ml_clasico_validacion_cruzada.csv`.
7. Entrena cada modelo con sus mejores hiperparámetros (`finalize_workflow()` + `fit()`).
8. Stacking: `stacks() %>% add_candidates() %>% blend_predictions() %>% fit_members()`. Un meta-modelo (lasso) aprende cuánto peso darle a cada candidato. Guarda los pesos en `outputs/ml_clasico_pesos_stack.csv`.
9. Predice las 41 notas de prueba con los cinco y guarda `data/processed/prueba_ml_clasico.csv` y las métricas en `outputs/ml_clasico_comparacion.csv`.
10. Guarda las 30 raíces que más usa el random forest (`outputs/ml_clasico_importancia.csv`).
11. Revisión: filas, NA, pesos del stack, raíces y una muestra de 5 sin texto.

Paquetes nuevos: `ranger`, `xgboost` y `stacks`, los de la sesión 20 (se instalaron de CRAN). Corrimos el script dos veces y sus cinco salidas salieron idénticas (md5). Tarda un minuto.

#### Resultado (1 de diciembre de 2026)

Desde el 1 de diciembre de 2026, 04c usa el mismo vocabulario que C, sin días, meses ni nombres propios. En las mismas 41 notas de prueba (32 de colectivo y 9 que no):

| Modelo | AUC en validación cruzada | Exactitud | Exactitud balanceada | Sensibilidad | Especificidad | AUC en prueba |
| --- | --- | --- | --- | --- | --- | --- |
| Árbol de decisión | 0.49 | 0.71 | 0.61 | 0.78 | 0.44 | 0.61 |
| Random forest | 0.79 | 0.56 | 0.56 | 0.56 | 0.56 | 0.57 |
| XGBoost | 0.55 | 0.29 | 0.55 | 0.09 | 1.00 | 0.44 |
| glmnet tuneado | 0.86 | 0.71 | 0.61 | 0.78 | 0.44 | 0.63 |
| Stacking | - | 0.71 | 0.45 | 0.91 | 0.00 | 0.57 |
| C (regresión logística, de 04) | 0.68 | 0.68 | 0.56 | 0.78 | 0.33 | 0.65 |

- Ninguno acierta más que decir siempre "sí" (0.78 en estas 41 notas), y ninguno se acerca a D. El árbol y glmnet sacan un poco más que C en exactitud balanceada (0.61 contra 0.56), pero con 41 notas esa diferencia es de un par de notas. (El AUC de C en validación cruzada es con todas sus notas; el de los clásicos, solo con las de entrenamiento.) El stack quedó solo con glmnet y casi siempre dice "sí", así que no reconoce ninguna nota que no sea de colectivo.
- El random forest y glmnet salen bien en la validación cruzada (AUC de 0.79 y 0.86) y mal en la prueba. Con 99 notas para entrenar, y unas 40 después de balancear, los árboles aprenden detalles de esas notas que no se repiten en otras. La sesión 20 lo advertía: el modelo más complejo no siempre gana.
- Las raíces que más usa el random forest son "cuerp", "colect", "forens" y "buscador": cuerpos y forense en notas donde la autoridad lleva el caso, colectivo y buscadora en las de colectivos. Ya no salen meses como "ener" (enero).
- Con más notas etiquetadas estos modelos podrían mejorar. Por ahora quedan como comparación, igual que C.

#### Cómo lo programamos (vibe coding)

Como en las sesiones 17 y 20, usamos un LLM como copiloto. Llenamos la plantilla de prompt de la sesión 20 (`Sesion 20 Otros modelos/prompt_estudiante.md`) con nuestros datos, leímos el código que salió, lo corrimos y lo corregimos. Este es el prompt:

```
Rol
Eres un ingeniero senior de machine learning y docente de un curso universitario
de ciencia de datos en R. Explicas con rigor pero con intuición, pensando en
estudiantes con estadística básica. Tu código es limpio, reproducible y está
comentado en español.

Contexto
Trabajo con notas de prensa sobre hallazgos de fosas clandestinas en México.
Tengo 140 notas con etiqueta hecha a mano (data/processed/prueba_modelo.csv,
filas "nota_completa" y "mismo_hallazgo"), con estas columnas:
  - id_base (texto): el hallazgo de la base al que pertenece la nota. No es
    predictor; sirve para que las notas de un mismo hallazgo queden juntas.
  - medio, id (texto): identifican la nota. No son predictores.
  - texto (texto): el texto completo de la nota (de notas_extraidas.csv).
    Es la única variable predictora.
  - quien_real (texto): quién encontró el sitio, etiquetado a mano.
La variable objetivo es colectivo: "si" si quien_real es "colectivo" o
"conjunto", "no" si no. Está desbalanceada: 79% "si" y 21% "no".
Ya tengo un modelo C (regresión logística con glmnet, penalty = 0.01 y
mixture = 0.5) evaluado en 41 notas de prueba (data/processed/prueba_modelo_c.csv).

Tarea
Quiero un script de R, end-to-end, que:
1. Use como prueba exactamente las 41 notas de prueba del modelo C, y entrene
   con las demás, sin que ningún id_base quede en los dos lados.
2. Convierta el texto en TF-IDF con la misma receta del modelo C
   (textrecipes: minúsculas, sin números, acentos ni puntuación, tokenizar,
   stopwords de tm, step_stem, step_tokenfilter(min_times = 3,
   max_tokens = 500), step_tfidf) y balancee con step_downsample.
3. Entrene y compare árbol de decisión (rpart), random forest (ranger),
   XGBoost (xgboost) y regresión logística regularizada (glmnet), tuneando
   sus hiperparámetros con validación cruzada agrupada por id_base.
4. Evalúe cada modelo con roc_auc, accuracy, bal_accuracy, sensitivity y
   specificity en las 41 notas de prueba.
5. Construya un ensamble por stacking con el paquete stacks y lo compare
   contra los modelos individuales.
6. Recomiende el mejor modelo y justifique la elección con las métricas.

Restricciones técnicas (obligatorias)
- Solo R, con tidymodels + tidyverse, textrecipes, themis y stacks.
- Librerías con library() al inicio; nada de pacman ni install.packages().
  Incluye tidymodels_prefer().
- Primera línea ejecutable: options(scipen = 999).
- Pipe %>%, nunca |>. Asignación con <-. Nombres en snake_case.
- No definas funciones propias con function() (salvo anónimas en lapply()).
  Para iterar, lapply().
- set.seed() antes de toda operación aleatoria.
- Rutas con here(), no rutas absolutas.
- Flujo canónico: split -> recipe -> model spec -> workflow -> tune ->
  evaluate -> finalize -> predict. Para el stacking, control_stack_grid().
- Comentarios en español que expliquen qué es un árbol, bagging contra
  boosting, la regularización L1/L2 y el stacking.
- Grillas chicas (grid = 6) y 5 pliegues.
- Al final, revisión: filas, NA y una muestra de 5 filas sin texto.

Formato de salida
Un solo script comentado, en el orden del flujo canónico, con una tabla
comparativa de mejor a peor y la recomendación con números.
```

Lo que revisamos y cambiamos del código que salió:

- `step_downsample()` no tenía semilla, y dos corridas daban resultados distintos (el AUC del stack pasó de 0.75 a 0.81). Le pusimos `seed = semilla` y desde entonces sale idéntico.
- Le pusimos nombre a los candidatos del stack (`add_candidates(..., name = "arbol")`) y dos regex para que sus pesos se lean ("glmnet (candidato 3)").
- Revisamos a mano que no hubiera `|>`, `=` como asignación ni `library()` a la mitad.
- Los avisos de que se pidieron más notas por hoja de las que había (`min_n`) son normales: después de balancear, cada pliegue entrena con unas 30 notas.

### 05_duplicados.R

Junta en una fila las notas que cuentan el mismo hallazgo.

1. Parámetros: entrada, salida y la regla de 3 días.
2. Se queda con las notas que cuentan un hallazgo y tienen estado. Las que no tienen municipio llevan la clave "<estado>-sin-municipio" para juntarse por estado.
3. Dentro de cada lugar, ordenadas por fecha, `lag()` trae la fecha de la nota anterior. Si pasaron más de 3 días empieza un hallazgo nuevo, y `cumsum()` los numera. Así un sitio que sale en la prensa cada 2 o 3 días queda en una sola fila.
4. `summarise()` arma una fila por hallazgo:
   - la primera fecha;
   - la cifra más reciente (`ultimo_valor()`);
   - la categoría que dice la mayoría de las notas, sin contar "no_especificado" (`mas_frecuente()`);
   - cuántas notas y cuántos medios lo reportaron, y todas sus ligas.
5. Le pone un id (`N0001`…) con `sprintf()` y agrega año y mes.
6. Guarda `data/processed/hallazgos.csv`. De 843 notas salen 558 hallazgos; 45 los reportaron 2 o más medios.
7. Revisión: hallazgos por año y quién, notas por hallazgo, NA y una muestra de 5 sin ligas. Límite: no distingue dos sitios distintos del mismo municipio en la misma semana.
8. X (noviembre de 2026). Los posts entran a la misma regla de 3 días, y cada hallazgo lleva tres columnas nuevas:
   - `verificacion`:
     - `confirmado` si junta posts de X y notas de los siete medios;
     - `solo_x` si solo viene de X;
     - `solo_medios` si es como antes;
   - `tipo_fuente`: qué tipos de cuentas lo reportaron, para filtrar en el reporte;
   - `n_cuentas_x`: cuántas cuentas de X lo reportaron. `n_medios` sigue contando solo los siete medios.

   En el piloto salieron 11 hallazgos `solo_x`; 2 ya estaban en la base.
9. Cifras de Claude (24 de noviembre de 2026). Con `usar_cifras_claude <- TRUE`, en las notas que leyó el modelo D:
   - se quitan las que, según D, no reportan un hallazgo concreto (`cuenta_hallazgo_d = FALSE`). Las que D no leyó se quedan;
   - la fecha del hallazgo es la que leyó D, si la dio y es creíble (desde 2023 y no después de la publicación). `as.Date(format = "%Y-%m-%d")` deja NA lo que no tiene esa forma;
   - fosas y cuerpos son los que leyó D, porque la regex de 03 sobreestimaba;
   - dos columnas nuevas, `fosas_bajo` y `fosas_alto`, cuentan las fosas con la regla de la Plataforma. `cifra_fosas()` toma la menor y la mayor cifra de las notas del hallazgo; si ninguna la dice, cuenta 1 si es fosa clandestina y 0 si son restos en superficie. Van antes de `num_fosas` dentro de `summarise()`, porque ahí una columna ya resumida tapa a la original.

### 05b_triage_x.R

Claude Sonnet 5.5 revisa las pistas que solo vienen de X (`verificacion == "solo_x"`). Es la revisión a mano que ya no tuvimos tiempo de hacer (24 de noviembre de 2026). Va después de 05 y antes de 06.

1. Parámetros:
   - modo (`TRIAGE_MODO`: `piloto` con 10 pistas, o `todo` en lote);
   - ventana de 30 días;
   - tope de 25 hallazgos conocidos por pista;
   - precios y archivos.
2. Instrucciones: qué es cada veredicto.
   - `hallazgo_nuevo`, `seguimiento`, `ficha_o_busqueda`, `no_es_hallazgo` o `no_se_sabe`;
   - la confianza (alta, media o baja);
   - `coincide_con`: el id de un hallazgo conocido, si es el mismo.
3. Funciones:
   - `ids_de_ligas()` saca los ids de los posts de las ligas del hallazgo. La regex `status/(\d+)` atrapa "x.com/cuenta/status/1790…" y guarda los dígitos;
   - `armar_prompt()` junta la pista, sus posts (ya sin nombres) y los hallazgos conocidos del mismo estado a 30 días o menos (la base y los de los siete medios).
4. Cada pista se reconoce por su id de 05 más sus ligas (`llave`). Si 05 renumera, un veredicto viejo no se pega a otra pista. Solo se mandan las pendientes.
5. Manda las pistas en lote, valida que `coincide_con` sea un id que existe y guarda `data/processed/triage_pistas_x.csv` (sin texto de los posts). Agrega su gasto a la bitácora.
6. Revisión: pistas por veredicto y confianza, cuántas coinciden con un hallazgo conocido y una muestra de 5.

Las pistas **siguen fuera de las cifras principales**: la regla del proyecto pide que las confirme un medio. 06 lleva el veredicto al mapa (`veredicto_modelo`, `confianza_modelo`) y el reporte lo muestra aparte. En el piloto (10 pistas, USD 0.03) salieron 7 hallazgos nuevos, 1 seguimiento, 1 ficha y 1 sin decidir.

### 05c_ligas_claude.R

Claude Sonnet 5.5 revisa las ligas de las notas de los siete medios antes de publicarlas. La regla del README dice "Tampoco ligas cuya dirección traiga el nombre de una víctima"; antes ninguna liga del scraper se publicaba porque nadie las había revisado.

1. Junta todas las ligas de notas de medios de los hallazgos (`urls` de 05, separadas por " | "). Quita las de X, que nunca se publican, y les pega el título de la nota.
2. Manda en lote las que no se han revisado. Claude contesta `nombre_victima`: si la dirección o el título traen el nombre de una víctima, de una persona desaparecida o asesinada, o de un familiar que la busca. Los nombres de funcionarios, periodistas, colectivos o lugares no cuentan.
3. Guarda `data/processed/revision_ligas.csv` (liga, si trae nombre y si se puede publicar; sin nombres) y el gasto.
4. 06 publica en el mapa la primera liga publicable de cada hallazgo.

Resultado del 24 de noviembre de 2026: de 863 ligas, 804 se pueden publicar y 59 traen el nombre de una víctima, así que no se publican. Costó USD 0.49.

### 06_brecha.R

Une la base de reportajes con los hallazgos nuevos y arma el panel para el mapa.

1. Parámetros: archivos, fecha de inicio (enero de 2024), la regla de 3 días y qué categorías cuentan como "colectivo" y como "respuesta negativa".
2. Clave de municipio para la base. Se busca el nombre en el catálogo del mismo estado. En un segundo intento se acepta un nombre oficial que empiece con el de la base (así "Silao" encuentra "Silao de la Victoria"), con `str_starts()`. Quedan 9 sin clave: son municipios múltiples o "no especificado".
3. Hallazgos del scraper que ya estaban en la base. Hay dos pruebas:
   - por liga: `separate_longer_delim()` pone cada liga en su fila;
   - por lugar y fecha: mismo municipio y a 3 días o menos.

   `anti_join()` los quita. De 558 quedan 495 nuevos.
4. Junta base y nuevos (`bind_rows()`), filtra desde 2024 y agrega nombres oficiales y el centroide del municipio (unidos por clave). Guarda `data/final/hallazgos_mapa.csv`.
   - Las ligas solo se publican para la base revisada a mano.
   - Las del scraper quedan vacías: nadie revisó si traen nombres.
5. Panel:
   - Cuenta por estado y mes: hallazgos, fosas, cuerpos, hallazgos por colectivos y con respuesta negativa.
   - `expand_grid()` arma la rejilla completa de 32 estados × meses. Los meses sin hallazgos quedan en 0 ("ninguno en la muestra", no "cero fosas") y los porcentajes en NA.
6. Une por estado y año las cifras de la Plataforma: fiscalía, FGR, prensa, brecha y respuesta documentada. Marca `fiscalia_cero_con_prensa` donde la fiscalía dice 0 y la prensa sí registró fosas. Guarda `data/final/panel_mes_entidad.csv` (1,120 filas).
7. Revisión:
   - hallazgos por año y fuente;
   - porcentajes nacionales con el aviso "muestra, no censo";
   - control de que la suma del panel sea igual a la del mapa;
   - NA y una muestra de 5 filas.
8. X (noviembre de 2026). Lo que viene de X no se mezcla con los 262 verificados:
   - Los que ya estaban en la base: un hallazgo de X que ya estaba en la base se quita, como cualquier otro del scraper.
   - Los `solo_x`: llevan `fuente = "x"` en `hallazgos_mapa.csv`, pero no entran a las cifras principales del panel. Van aparte, en la columna `hallazgos_solo_x`.
   - Los `confirmado`: cuentan como `scraper`.
   - La base: lleva `verificacion = "base_verificada"` y `tipo_fuente = "base"`.
   - Error corregido: también se escribe `stringr::fixed()`, por la misma razón que en 04.
9. Claude (24 de noviembre de 2026). Tres columnas o usos nuevos en `hallazgos_mapa.csv`:
   - Ligas: cada hallazgo del scraper lleva la primera de sus ligas que 05c marcó como publicable; si no hay, queda vacía. Antes ninguna liga del scraper se publicaba.
   - Fosas: `fosas_bajo` y `fosas_alto`, con la regla de la Plataforma. En la base son la cifra capturada a mano, o 1 si es fosa y no la tiene. El panel suma `fosas_muestra_bajo` y `fosas_muestra_alto` por estado y año, para comparar fosas con fosas.
   - Pistas de X: `veredicto_modelo` y `confianza_modelo` vienen del triage (05b). Se unen por la `llave` (id de 05 más sus ligas), así que un veredicto viejo no se pega a otra pista. Las columnas nuevas van al final, para no romper lo que ya las leía por posición.

### 07_validacion.R

Revisa que los resultados tengan sentido. No es parte de la corrida mensual.

1. `metricas()` recibe la etiqueta real y la predicha y regresa, por categoría:
   - cuántas había y cuántas predijo el modelo;
   - la precisión: de las que el modelo puso en la categoría, cuántas sí eran;
   - el recall: de las que sí eran, cuántas encontró;
   - y la exactitud total.
2. Tres `for` recorren cada tipo de texto, modelo (A y B) y variable, y juntan todo en `outputs/validacion_modelo.csv`.
3. Cobertura. Compara los hallazgos por estado en 2024 + 2025 con las fosas de la Plataforma, con `cor(method = "spearman")`. Reproduce exactamente la hoja Verificacion del Excel:
   - base contra prensa: 0.81;
   - base contra fiscalías: 0.68;
   - prensa contra fiscalías: 0.66.

   Con la muestra completa (base + scraper) da 0.77 y 0.65. Guarda `outputs/validacion_estados.csv` y una gráfica con ggplot2 en `outputs/figuras/`.
4. Causa en Común. Compara las fosas de la muestra con las de Causa en Común:
   - la base sola tiene 179 fosas en 2025 (Causa en Común: 301) y 89 de enero a abril de 2026 (Causa en Común: 157);
   - la muestra completa suma más que Causa en Común, porque un sitio que se excava por semanas sale en varias notas con la cifra acumulada.

   Por eso el reporte cuenta hallazgos y solo suma fosas de la base.
5. Control de 01a. La suma por municipio de la Plataforma da lo mismo que la tabla por estado (786, 18, 585 en 2024; 651, 32, 433 en 2025).
6. Antes y después de X (sección 5 del script).
   - Qué compara: `outputs/hallazgos_mapa_sin_x.csv` (el mapa de hallazgos corrido con `INCLUIR_X = "FALSE"`, guardado el 19 de noviembre de 2026) contra el mapa actual.
   - Qué guarda:
     - `outputs/comparacion_x_estado.csv`, por estado: antes, en las cifras ahora, confirmados por X, solo X y cambio;
     - `outputs/comparacion_x_tipo_fuente.csv`: cuántos hallazgos confirmados y `solo_x` vienen de cuentas de medios, de instituciones o del ámbito.
   - Cobertura: la sección 2 ya no cuenta los `solo_x`. Así su Spearman no se mezcla con lo que nadie confirmó.

   Resultado del 20 de noviembre de 2026:
   - Cifras: pasaron de 753 a 748. Algunos posts de X quedaron entre dos notas del mismo municipio y la regla de 3 días las juntó en un solo hallazgo; por eso Sonora, Sinaloa, Ciudad de México y Michoacán tienen uno o dos menos.
   - Confirmados: X confirmó 89 hallazgos de los siete medios.
   - Solo X: 1,343 hallazgos, aparte de las cifras.
     - 708 traen municipio y 635 solo el estado.
     - La mitad tiene un solo post; 249 los reportaron 2 o más cuentas de X.
     - 870 no dicen quién encontró el sitio.

     Son pistas para revisar, no cifras.
   - Lo que más crece son los estados que tenían poca información, que era lo que buscábamos:
     - Puebla, de 5 hallazgos a 143 `solo_x` más;
     - Estado de México, de 9 a 70 más;
     - Chihuahua, de 23 a 66 más;
     - Colima, de 6 a 49 más;
     - Hidalgo, de 1 a 30 más;
     - Durango, de 2 a 29 más;
     - Quintana Roo, de 5 a 32 más;
     - Tlaxcala, de 2 a 18 más.
   - Por tipo de cuenta: casi todo viene de medios (89 confirmados y 1,298 `solo_x`); de instituciones, 10 confirmados y 50 `solo_x`; del ámbito, 1 y 16.
7. Modelos A, B y C en la pregunta sí/no "colectivo" (sección 1b del script). Con yardstick, como en la sesión 15:
   - un `for` recorre `pred_a`, `pred_b` y `pred_c` y calcula `metric_set(accuracy, bal_accuracy, sensitivity, specificity, precision)` en las mismas 41 notas de prueba;
   - para C, que da una probabilidad, también `roc_auc()` y la curva ROC con `roc_curve()` + ggplot2.

   Guarda `outputs/validacion_modelo_c.csv`, `outputs/figuras/modelo_c_curva_roc.png` y los puntos de la curva en `outputs/modelo_c_curva_roc.csv`, que el reporte usa para dibujarla interactiva. Los resultados están en la sección de 04.

   Con X (20 de noviembre de 2026). `metricas_colectivo()` recibe una prueba y su nombre, y regresa las métricas de A, B y C con una columna `conjunto`. Se llama dos veces: "Notas de medios" (las 41 de siempre, idénticas) y "Posts de X" (aparte). La curva ROC trae una línea por conjunto. En los 46 posts de X:

   | Modelo | Exactitud | Exactitud balanceada | Sensibilidad | Especificidad | Precisión | AUC |
   | --- | --- | --- | --- | --- | --- | --- |
   | A (regex) | 0.54 | 0.73 | 0.46 | 1.00 | 1.00 | - |
   | B (LLM) | 0.70 | 0.76 | 0.67 | 0.86 | 0.96 | - |
   | C (regresión logística) | 0.83 | 0.72 | 0.87 | 0.57 | 0.92 | 0.88 |

   El modelo C, entrenado solo con notas de medios, también ordena bien los posts de X. En los 294 posts:

   | Modelo | Quién encontró | Respuesta de la autoridad |
   | --- | --- | --- |
   | A | 39% (53% en notas) | 12% |
   | B | 46% | 65% |

   - A falla más porque los posts son cortos y casi nunca dicen quién encontró el sitio ni qué hizo la autoridad.
   - B saca 65% en la respuesta de la autoridad porque 212 de los 294 casos son "acudió y procesó" y B dice eso 245 veces. En las respuestas negativas sigue fallando: de 51 casos de "minimizó o negó" encuentra 1, el mismo patrón que en las notas.

   B en las notas de medios cambió un poco (20 de noviembre de 2026), y no es por X. Había 2 notas de la prueba que el LLM no había podido clasificar el 8 de noviembre (188 de 190); ahora sí tienen respuesta. Por eso:
   - en las notas del mismo hallazgo, B pasó de 121 a 123 notas: quién encontró, de 50% a 49%; respuesta, de 56% a 57%;
   - en la pregunta sí/no de colectivo, B pasó de 40 a 41 notas: exactitud de 0.70 a 0.68, balanceada de 0.58 a 0.56, especificidad de 0.38 a 0.33.

   A y C no cambiaron.

#### Modelo D (24 de noviembre de 2026)

1. Une a la prueba las respuestas de D (`notas_claude.csv`, por medio e id) y las mide igual que A y B, con el mismo `for` (ahora con `"d"`).
2. Tabla nueva `outputs/validacion_negativas.csv`: para cada tipo de texto y modelo, cuántas respuestas negativas había, cuántas marcó el modelo y cuántas acertó (recall y precisión), con las cuatro negativas juntas. Es la métrica que más importa para el reporte.
3. En la pregunta sí/no, `leer_prueba_c()` agrega `pred_d` (D dice colectivo o conjunto = "sí"). `metricas_colectivo()` recorre ahora A, B, C y D.
4. Los resultados están en 04b.

#### Modelo E, modelos clásicos, cifras, etiquetado manual y criterios (30 de noviembre de 2026)

1. `leer_claude()` lee las respuestas de D (`notas_claude.csv`) o de E (`notas_opus.csv`). Los `for` de la sección 1 y de las negativas recorren ahora A, B, D y E.
2. Sección 1b: `pivot_wider()` pone las predicciones de 04c en una columna por modelo (`pred_arbol`, `prob_si_arbol`...). `metricas_colectivo()` recorre A, B, C, D, E y los cinco clásicos, y calcula el AUC de todos los que dan probabilidad (C y los clásicos). Los nombres de las tablas salen de `nombres_modelos`.
3. Sección 1c (nueva): fosas, cuerpos y fecha contra la base de reportajes, que también trae esas cifras hechas a mano. Compara la regex de 03, D y E en las notas con la misma liga que la base y, como referencia, en otras notas del mismo hallazgo. Fosas y cuerpos aciertan si dan el mismo número; la fecha, si queda a 3 días o menos. Guarda `outputs/validacion_cifras.csv`. En las notas del mismo hallazgo la fecha de la regex sale 100% por construcción: así se eligieron esas notas.
4. Sección 1d (nueva): si el equipo ya llenó la plantilla de 07b, compara cada etiqueta con la regla de 03, A, D y E (`habla_de_fosas`, `cuenta_hallazgo`, quién, respuesta, fosas y cuerpos) y guarda `outputs/validacion_etiquetado_manual.csv`. Si la plantilla sigue vacía, solo lo avisa.
5. Sección 6 (nueva): criterios de investigación. Periodo, cuántas notas deja pasar cada paso, qué tan útil es cada término del filtro de 02 y cuántos hallazgos salen con ventanas de 1, 2, 3, 5, 7 y 14 días. Guarda `outputs/criterios_revision.csv`. Los resultados y lo que concluimos están en "Criterios de investigación", al principio de este documento.

#### Etiquetado con propuesta de E (2 de diciembre de 2026)

La sección 1d ahora solo cuenta las filas con `revisado = si` (acepta también "Sí", con acento o mayúscula). Agrega la cifra `propuestas_e_sin_cambios`: de las notas revisadas, cuántas quedaron igual que la propuesta de E en las seis columnas que usan las cifras (el municipio no cuenta). Las fechas se leen en AAAA-MM-DD o en DD/MM/AAAA, por si Excel las cambia, y fosas y cuerpos se comparan como números. Lo probamos marcando 5 filas como revisadas, con una corrección (salieron 4 sin cambios y 1 corregida), y después regresamos el archivo a como estaba.

### 07b_plantilla_etiquetado.R

Arma la muestra del etiquetado manual. La primera versión (30 de noviembre de 2026) sacaba 100 notas al azar de todas; la retroalimentación del 1 de diciembre pidió medir los filtros y la sensibilidad de D en notas del scraper, así que ahora la muestra sale de tres grupos.

1. Lee `notas_clasificadas.csv` (solo los siete medios), `nota_hallazgo.csv` (de 05: a qué hallazgo quedó cada nota) y `hallazgos_mapa.csv` (los hallazgos del scraper que quedaron).
2. Con `set.seed(2026)` saca:
   - 40 notas que descartó la regla de 03 (`menciona_hallazgo = FALSE`, hay 1,103);
   - 30 notas que descartó D (`cuenta_hallazgo_d = FALSE`, hay 113);
   - 30 notas que sí se contaron: primero sortea 30 hallazgos del scraper y después una nota de cada uno, para no repetir caso.
3. Revuelve las 100 (`slice_sample(prop = 1)`), les pone un id (E001 a E100) y las reparte en 4 archivos de 25, uno por integrante: `data/raw/etiquetas/etiquetado_1.csv` a `etiquetado_4.csv`.
4. Cada archivo trae id, medio, fecha de publicación, título y liga, y las columnas por llenar. No dice de qué grupo salió la nota ni qué contestó D. Desde el 2 de diciembre de 2026 esas columnas traen la propuesta del modelo E (ver 07c) y hay una columna más al final, `revisado`.
5. La clave (id, archivo, grupo, medio e id de la nota) se guarda aparte en `data/processed/etiquetado_muestra.csv`. 07 la usa para saber el grupo de cada nota.
6. Si los archivos ya existen, no los toca. Revisión: notas por archivo y grupo, por medio, NA y una muestra de 5 sin título ni liga.

Salieron 26 notas de Zeta Tijuana, 23 de Revista Espejo, 20 de La Voz de Michoacán, 17 de Proyecto Puente, 8 de Zona Docs, 4 de A dónde van los desaparecidos y 2 de Pie de Página. La plantilla anterior (`etiquetado_manual.csv`) sigue en la carpeta, pero 07 ya no la lee.

#### Cómo revisarla

Se abre en Excel. Cada fila ya trae la propuesta del modelo E (07c). Por cada fila se lee la nota en su liga, se corrige lo que esté mal en estas columnas y, al terminar, se pone `si` en `revisado`. Solo cuentan las filas con `revisado = si`; una nota que no se alcanzó a leer se deja sin marcar.

| Columna | Qué poner |
| --- | --- |
| `reporta_hallazgo` | `si` si reporta el hallazgo de un sitio concreto, con lugar o fecha; `no` si es opinión, aniversario, cifras generales, marcha, juicio o si no trata de fosas |
| `quien_encontro` | Solo si `reporta_hallazgo` es `si`. Una categoría de `data/raw/reportajes/diccionario.csv`: `colectivo`, `conjunto`, `autoridad`, `ciudadano_denuncia` o `no_especificado` |
| `respuesta_autoridad` | Solo si `reporta_hallazgo` es `si`: `acudio_proceso`, `acudio_con_retraso`, `no_acudio`, `colectivo_proceso_solo`, `amenazas_criminalizacion`, `minimizo_nego` o `no_especificado` |
| `num_fosas`, `num_cuerpos` | El número que dice la nota; vacío si no lo dice |
| `fecha_hallazgo` | AAAA-MM-DD si la nota permite saberla; vacío si no |
| `municipio` | El nombre del municipio, si la nota lo dice |
| `comentario` | Dudas. Sin nombres de víctimas |
| `revisado` | `si` cuando ya se leyó la nota y se corrigió la fila |

Reglas: usar exactamente las palabras de las categorías (sin acentos ni mayúsculas), no adivinar lo que la nota no dice, y si hay varios hallazgos, etiquetar el principal (el del título). No hay que aceptar la propuesta por estar ahí: si la nota no la confirma, se corrige. Al guardar en Excel se elige "CSV UTF-8" para no perder los acentos; si Excel cambia las fechas a DD/MM/AAAA, 07 las lee igual. 07 se puede correr en cualquier momento: cuenta las filas revisadas hasta ese momento y el reporte dice cuántas son.

### 07c_propuesta_etiquetas.R

Lo agregamos el 2 de diciembre de 2026 porque no alcanzaba el tiempo para etiquetar las 100 notas desde cero. El modelo E (Claude Opus 5.5) lee cada nota y propone la etiqueta, y el equipo la revisa. Usamos E y no D porque D es el modelo que se está midiendo.

1. Lee la clave de 07b (`etiquetado_muestra.csv`) y el texto de cada nota (`notas_clasificadas.csv`).
2. Le manda a E cada nota con su fecha de publicación y las mismas reglas que sigue el equipo (las de "Cómo revisarla", con las definiciones del diccionario). E contesta en JSON con las columnas de la plantilla: `reporta_hallazgo`, `quien_encontro`, `respuesta_autoridad`, `num_fosas`, `num_cuerpos`, `fecha_hallazgo` y `municipio`. Quién y respuesta solo van si `reporta_hallazgo` es `si`. Se le pide que no escriba nombres de personas en ningún campo.
3. Usa `parallel_chat_structured()` de ellmer, como el piloto de 04b, con esfuerzo de razonamiento alto (en 04b E usó bajo, pero ahí eran miles de notas). Antes de mandar estima el costo con el largo de las notas y se detiene si Opus pasaría su tope de USD 30.
4. Guarda la propuesta tal cual en `data/processed/etiquetado_propuesta.csv` (07 la usa para contar cuántas corrigió el equipo) y anota el gasto en `bitacora_claude.csv` con `modo = "etiquetado"`.
5. Escribe la propuesta en los cuatro archivos del equipo, solo en las filas vacías, y agrega la columna `revisado` al final. Una fila que el equipo ya empezó no se toca. Los guarda con `write_excel_csv()`, que es `write_csv()` con una marca al inicio para que Excel lea bien los acentos.
6. Lo que ya tiene propuesta con la misma versión de instrucciones (`etiq_v1`) no se vuelve a mandar. Para probar con pocas notas: `Sys.setenv(ETIQ_N = "3")`.

Resultado (2 de diciembre de 2026): las 100 notas tienen propuesta. Primero mandamos 3 de prueba y después las otras 97. Costó USD 1.39, con unos 2,560 tokens de entrada y 180 de salida por nota. E propone que reportan un hallazgo 26 de las 30 notas que sí se contaron, 3 de las 30 que descartó D y 4 de las 40 que descartó la regla de 03. Esas cifras son solo de E y no entran a ningún resultado: las que cuentan son las que revise el equipo.

Límites, que también dice el reporte: ver la propuesta antes de leer la nota puede hacer que la aceptemos aunque tengamos dudas (sesgo de anclaje), y E y D son modelos de la misma empresa, así que pueden fallar en las mismas notas. Si eso pasa, D sale mejor de lo que es.

### 08_analisis_texto.R

Análisis de texto (NLP) de las notas de los siete medios (1,967 el 1 de diciembre de 2026): de qué hablan y qué temas aparecen. Sigue las sesiones 13 (lematización y TF-IDF) y 17 (modelado de tópicos). No es parte de la corrida mensual.

1. Parámetros arriba del script:
   - las rutas;
   - los tipos de palabra que se conservan (`NOUN`, `ADJ`, `VERB`);
   - las palabras vacías extra ("ser", "señalar", "año"…);
   - el filtro de frecuencia: al menos 10 notas y no más de la mitad;
   - para el TF-IDF, el mínimo de notas del medio donde sale una palabra (`min_notas_medio`, 5) y la parte de veces con mayúscula a media frase a partir de la cual se toma como nombre propio (`parte_mayusculas`, la mitad);
   - el archivo de correcciones de lemas (`data/raw/correcciones_lemas.csv`);
   - los valores de k que se prueban (4, 6, 8, 10 y 12) y la semilla;
   - el tamaño del lote para lematizar (200).
2. Lematizar con udpipe. El modelo de español se baja una vez a `data/raw/udpipe/`. Un `for` recorre las notas de 200 en 200, y `udpipe_annotate()` + `as.data.frame()` da una fila por palabra con su lema ("hallaron" queda como "hallar") y su tipo.
   - Solo se quedan sustantivos, adjetivos y verbos. Quitar los nombres propios (`PROPN`) es una decisión ética: así ningún nombre de víctima llega a las gráficas.
   - El resultado se guarda en `notas_lemas.csv` y funciona como caché: la siguiente vez solo se lematizan las notas nuevas. La primera vez tarda unos 25 minutos.
3. Limpiar:
   - Corrige lemas que udpipe deja mal, con `data/raw/correcciones_lemas.csv` (dos columnas: `lema_malo` y `lema_bueno`). Se aplica justo después de leer la caché, con `left_join()` y `coalesce()`. Desde el 1 de diciembre de 2026 corrige "foso" (udpipe lematiza "fosas" como "foso"), "narcofoso", "clandestino" (para que "fosa clandestina" sea un solo bigrama), "localizado", "reitero", "periciales" y "respeter". Efecto secundario: "crematorio clandestino" sale como "crematorio clandestina". Para corregir otro lema basta con agregar una fila al archivo, que es el único de `data/raw/` que se sube al repositorio.
   - Quita palabras. Salen:
     - las stopwords de `tm` y las palabras vacías extra;
     - las palabras de plantilla (`palabras_plantilla`). Son textos que los medios pegan a muchas notas: el aviso "Este material puede ser libremente reproducido… sobre las lógicas de la desaparición", que se repite en 4 medios; "Foto de portada"; biografías; y hashtags como #MediosAliados. En la primera corrida dominaban el TF-IDF;
     - por ética, las palabras que pueden ser un nombre (`palabras_nombre`: "dolores", "doña");
     - las palabras de menos de 3 letras y lo que no sean letras.
   - Arma el vocabulario con el filtro de frecuencia documental, como en la sesión 17.
4. Frecuencias y bigramas. En las notas que cuentan un hallazgo:
   - las 20 palabras que salen en más notas;
   - los 15 pares de palabras seguidas más comunes. `lead()` trae la palabra siguiente dentro de la misma oración.
5. TF-IDF por medio. Cada medio es un "documento" y `bind_tf_idf()` da las 10 palabras que más distinguen a cada uno. Sirve para ver el sesgo de cada fuente. Desde el 1 de diciembre de 2026:
   - solo entran las palabras que el medio usa en 5 notas o más, para que no lo dominen palabras sueltas;
   - de las 25 con más TF-IDF de cada medio se quitan las que, en el texto original, van con mayúscula a media frase en más de la mitad de las veces: suelen ser nombres propios. `mayusculas()` lo mide con una regex que no cuenta la primera palabra después de un punto. En la corrida del 1 de diciembre se quitaron "batallón", "columnista", "tomo", "huerta", "marina", "cuesta", "semefos", "hindú" y "semanario".
6. Tópicos con LDA:
   - Matriz: `cast_dtm()` arma la matriz documento-término.
   - Número de tópicos: se elige con la perplejidad. Se entrena `LDA()` con el 80% de las notas para cada k y se mide `perplexity()` en el 20% que no vio. Gana el k con la perplejidad más baja. Ojo: la perplejidad baja siempre al subir k (de 1,767 con k = 4 a 1,610 con k = 12 en la corrida del 1 de diciembre de 2026), así que el elegido es el más alto que se probó. Las métricas de ldatuning y la estabilidad están en 08b. No probamos más de 12 porque con más tópicos ya no se pueden leer ni nombrar.
   - Modelo final: se entrena con todas las notas.
   - Palabras de cada tópico: `tidy(matrix = "beta")` da la probabilidad de cada palabra en cada tópico. La etiqueta de cada tópico se arma sola con sus 4 palabras principales. El número lleva dos dígitos (T01…T12) para que las gráficas no pongan T10 antes de T2.
   - Tópico de cada nota: `tidy(matrix = "gamma")` da la mezcla de tópicos de cada nota, y el tópico dominante es el de mayor gamma.
7. Mapa de calor y tendencia:
   - `geom_tile()` muestra qué parte de las notas de cada estado (los 12 con más notas) tiene a cada tópico como dominante.
   - Una gráfica de barras apiladas muestra el peso de cada tópico por año.
8. Posts de X, aparte (sección 6, desde el 20 de noviembre de 2026):
   - Lematización: también se lematizan los posts de X; quedan en la misma caché.
   - Secciones 2 a 5: usan solo las notas de medios (`filter(fuente != "x")`), así que las palabras, el TF-IDF y los 12 tópicos no cambian por X.
   - La sección 6 hace lo mismo para los posts de X que cuentan un hallazgo:
     - palabras y bigramas más frecuentes (`texto_01b_palabras_frecuentes_x.csv`, `texto_02b_bigramas_x.csv`);
     - en qué tópico cae cada post. `posterior()` usa el modelo LDA ya entrenado, sin volver a entrenarlo; probamos que empata las palabras por su nombre.
   - Resultado: `texto_08_topicos_por_fuente.csv` y `figuras/texto_08_topicos_por_fuente.png` dicen qué parte de las notas y qué parte de los posts tiene cada tópico como el principal.
   - De X se quitan "[nombre]", "[cuenta]" e "[iniciales]", que puso 01d.
9. Guardar y revisar. Guarda 7 figuras `outputs/figuras/texto_*.png`, `outputs/texto_palabras_por_topico.csv`, `outputs/texto_topicos_por_nota.csv` y los datos de cada gráfica (`outputs/texto_0*.csv`), todo sin texto ni ligas. El reporte dibuja las gráficas interactivas con esos CSV. Imprime notas analizadas, la tabla de perplejidad, las etiquetas, las notas por tópico, NA y una muestra de 5.

#### Resultado (1 de diciembre de 2026)

Son 1,967 notas y un vocabulario de 5,641 palabras después del filtro. Los tópicos cambiaron respecto a la corrida del 12 de noviembre de 2026, por dos razones: las 42 notas de noviembre de 2026, que la corrida anterior no tenía, y las correcciones de lemas. De los 12 tópicos anteriores, 10 tienen pareja en los nuevos (comparten 5 o más de sus 10 palabras), pero todos cambiaron de número. El de los mineros de Concordia y el de familias frente a comisiones desaparecieron, y salieron uno de hallazgos en campo y otro de testimonios.

- Palabras y bigramas: las palabras más frecuentes en las notas de hallazgo son "resto", "localizar", "fiscalía", "encontrar", "hallazgo" y "persona". Los bigramas más comunes son "fiscalía general", "resto humano", "fosa clandestina" (ya como un solo par), "persona desaparecido" y "resto óseo".
- TF-IDF por medio. Muestra el sesgo de cada fuente:
  - La Voz de Michoacán escribe en tono de nota roja ("putrefacto", "cerril", "balear", "finado");
  - Zeta, de la frontera ("bajacaliforniano", "visa", "narcomenudista");
  - Pie de Página, A dónde van los desaparecidos y Zona Docs, de memoria y derechos ("normalista", "contrainsurgencia", "guerrillero");
  - Revista Espejo, de Sinaloa ("sindicatura", "narcoguerra");
  - Proyecto Puente, de la búsqueda en Sonora ("sonorense", "hielera", "canino").
- 12 tópicos. Los nombres los pusimos al leer sus palabras principales y los títulos de sus notas más típicas. "Se repite" dice si el tópico vuelve a salir con otras dos semillas (ver 08b):

| Tópico | Palabras principales | Nombre | Notas donde domina | Se repite |
| --- | --- | --- | --- | --- |
| T05 | colonia, hombre, homicidio, municipio | Nota roja local | 488 | Sí |
| T02 | zona, realizar, óseo, predio | Hallazgos en campo: restos y predios | 381 | Sí |
| T09 | gobierno, familia, forzado, nacional | Cifras, leyes e instituciones | 223 | No |
| T10 | hijo, familia, madre, buscar | Madres buscadoras y familias | 189 | Sí |
| T06 | violencia, familia, mujer, vida | Crónica, cultura y memoria | 151 | No |
| T01 | rancho, reclutamiento, prenda, exterminio | Rancho Izaguirre | 123 | No |
| T08 | estudiante, gobierno, presidente, normalista | Ayotzinapa y justicia penal | 114 | Sí |
| T11 | agua, grupo, criminal, crimen | Crimen organizado y territorio | 104 | No |
| T04 | forense, identificación, información, registro | Crisis forense e identificación | 81 | Sí |
| T03 | violencia, derecho, forzado, grupo | Desaparición forzada y derechos humanos | 72 | Sí |
| T12 | saber, pasar, llevar, policía | Testimonios e investigaciones largas | 23 | No |
| T07 | periodista, medio, llegar, saber | Periodismo bajo amenaza | 18 | Sí |

- Las notas de los mineros de Concordia quedaron sobre todo en T10, donde "minero" está entre las palabras principales, y en T11.
- Mapa de calor de tópicos por estado. En Baja California, Baja California Sur, Michoacán y Sinaloa domina la nota roja (T05). En Sonora, Chihuahua y Tamaulipas, los hallazgos en campo (T02). En Jalisco pesa más Rancho Izaguirre (T01), en Guerrero Ayotzinapa (T08), y en Ciudad de México y Coahuila las madres buscadoras (T10).
- Ética. En ninguna figura sale un nombre de persona. Los nombres propios se quitan con udpipe, y "dolores" y "doña", a mano. Las únicas palabras de lugar que quedan son gentilicios y nombres de colonias.
- Si se vuelve a correr: LDA es sensible. Con otras notas, otro k u otra semilla, los tópicos cambian de número y de contenido. Las etiquetas se arman solas, pero los nombres de esta tabla hay que revisarlos a mano.

### 09_figuras_presentacion.R

Hace las seis imágenes fijas de la presentación final (27 de noviembre de 2026). No cambia ningún dato: lee `data/final` y los mapas del INEGI y guarda PNG en `outputs/figuras/ppt_*.png`, de 1600 × 900 píxeles (16:9).

1. Parámetros. Tamaño (`ancho`, `alto`, `dpi`), los colores de fondo y los mismos colores del reporte: naranja para colectivos, violeta para autoridad, aguamarina para ciudadano, gris para "no lo dice" y rojo para las respuestas negativas.
2. Leer datos. Lee `hallazgos_mapa.csv` con `filter(fuente != "x")`, porque las cifras de la presentación son de la muestra, como en el reporte, y `panel_mes_entidad.csv` para los meses. También los contornos de estados y municipios.
3. `guardar()`. Es una función chica que recibe la gráfica y un nombre y la guarda con `ggsave()` en el tamaño de los parámetros. Así las seis salen iguales.
4. Las seis figuras:
   - `ppt_portada.png`: el mapa oscuro de la portada, con un punto brillante por municipio. `coord_sf(xlim = c(-142, -86.4))` corre a México a la derecha para dejar espacio al título;
   - `ppt_tendencia.png`: hallazgos por mes con su línea de tendencia (`geom_smooth(method = "lm")`, la misma regresión lineal del reporte), con fechas cada seis meses para que no se encimen;
   - `ppt_quien.png`: quién encontró, de mayor a menor;
   - `ppt_colectivos_estado.png`: % por colectivos en cada estado con 10 hallazgos o más;
   - `ppt_autoridad.png`: la respuesta de la autoridad, con las negativas en rojo arriba;
   - `ppt_mapa_calor.png`: el mapa de calor por municipio, con cortes de Jenks y la paleta YlOrRd.
5. Letra grande. `theme_minimal(base_size = 20)` y etiquetas de 21 a 22 puntos, para que se lean proyectadas. La primera versión usaba 15 y no se leía en la pantalla.
6. Revisión. Cuenta los PNG guardados, su peso y cuántos hallazgos de la muestra se usaron, y recuerda que es una muestra, no un censo.

La presentación misma no está en la carpeta: son 18 diapositivas con notas del orador, que se descargan como PowerPoint. Si los datos cambian, se corre 09 y se cambian las imágenes y las cifras de la presentación a mano, con `reporte/guion_presentacion.md` como guía.

### 08b_numero_topicos.R

Revisa si k = 12 tópicos tiene sustento (retroalimentación del 1 de diciembre de 2026). No cambia nada de 08; solo guarda evidencia. Tarda más de una hora, así que no es parte de la corrida mensual.

1. Arma la misma matriz documento-término de 08, desde la caché de lemas y con las mismas correcciones y filtros (si cambia la limpieza en 08, hay que cambiarla aquí).
2. `FindTopicsNumber()` (paquete ldatuning) entrena un LDA para cada k de 4 a 20, repartidos en 6 procesos de R, y calcula tres métricas: CaoJuan2009 y Arun2010 (menor es mejor) y Deveaud2014 (mayor es mejor). Guarda `outputs/texto_09_metricas_k.csv` y la gráfica `outputs/figuras/texto_09_metricas_k.png`, con cada métrica reescalada de 0 a 1.
3. Estabilidad: entrena k = 12 con tres semillas a la vez (`makeCluster()` + `parLapply()`) y empareja cada tópico de la corrida de 08 con el tópico de cada otra corrida con el que comparte más de sus 10 palabras principales. Un tópico se repite si comparte 5 o más en las dos. Guarda `outputs/texto_10_estabilidad_k12.csv`.

ldatuning ya no está en CRAN para R 4.6; se instaló de su archivo histórico (`ldatuning_1.0.2.tar.gz`) junto con su dependencia Rmpfr.

### 10_revision_retro.R

Revisa, con los datos que ya teníamos, las 34 cifras que citó el profesor en la retroalimentación del 1 de diciembre de 2026, antes de cambiar nada. Guarda `outputs/revision_retro.csv` con la cifra, el valor del profesor, el nuestro y si coincide. Las 34 coincidieron. En el modelo C, la exactitud y el AUC en validación cruzada valían las dos 0.757: el profesor citó la exactitud y el reporte el AUC, y las dos eran correctas. Si se vuelve a correr después de los cambios, las cifras de duplicados ya no coinciden, y es lo esperado.

### 00_actualizar_mes.R

Corre todo cada mes.

1. Calcula las fechas: del primer día del mes anterior hasta hoy, con `format(hoy, "%Y-%m-01")`. Así recoge también las notas publicadas tarde; las repetidas se quitan en 02.
2. Manda las fechas a 01b con `Sys.setenv()` (variables `FECHA_INICIO` y `FECHA_FIN`). Así no hay que editar 01b.
3. Un `for` corre 01b, 02, 03, 04, 05 y 06 con `source(..., local = new.env())`: cada script en un espacio limpio, sin ver los objetos de los demás.
4. Borra las variables de entorno con `Sys.unsetenv()`.
5. Renderiza el reporte con `quarto::quarto_render()`. En RStudio Quarto ya viene instalado. Fuera de RStudio hay que decirle dónde está con la variable `QUARTO_PATH`; en esta computadora es `D:/RStudio/resources/app/bin/quarto/bin/quarto.exe`.
6. Imprime cuándo se actualizó cada archivo final.
7. X (noviembre de 2026). El `for` ahora corre 01b, 01e (quitar los posts borrados) y 01d (bajar los posts del mes, con un tope de `x_max_posts = 1000`), antes de 02. Si no hay `TWITTERAPI_IO_KEY` en `.Renviron`, se salta 01d y 01e, y lo demás corre igual.
8. Claude (24 de noviembre de 2026). El orden queda: 01b, 01e, 01d, 01f, 02, 03, 04b, 04, 05, 05b, 05c y 06. Los nuevos son 01f, 04b, 05b y 05c.
   - `scripts_claude` lista los cuatro scripts de Claude. Si no hay `ANTHROPIC_API_KEY`, se saltan y 04 usa el modelo A.
   - `CLAUDE_MODO` y `TRIAGE_MODO` se ponen en "todo": cada mes solo se manda lo nuevo, en lote.
   - Un lote puede tardar de minutos a horas. Si se corta, se vuelve a correr 00 y recoge los resultados sin pagar de nuevo.

#### Primera corrida con X completa (24 de noviembre de 2026)

- Fue sin el LLM local (`USAR_LLM=FALSE`) y del 1 de octubre al 24 de noviembre.
- La primera vez se detuvo por falta de memoria. La volvimos a correr después de cerrar otros programas.
- Resultado:
  - 01b bajó 121 notas nuevas;
  - 01e revisó 4,508 posts (ninguno borrado, USD 0.69);
  - 01d bajó 141 posts (USD 0.02);
  - la muestra pasó de 748 a 763 hallazgos, todavía con el modelo A.

## Reporte y outputs

`reporte/reporte.qmd` es el producto final. Sale un solo HTML (`reporte.html`, con `embed-resources: true`) que se puede compartir.

### Diseño (18 de noviembre de 2026)

Para que el reporte no se vea todo blanco:

- Estilos propios. El encabezado usa `theme: [cosmo, estilos.scss]`. `reporte/estilos.scss` cambia los colores de Bootstrap: fondo crema, títulos en ciruela y ligas en vino. También agrega:
  - el banner del título con degradado (`title-block-banner: true`);
  - una barra naranja en cada sección;
  - cada gráfica, mapa y tabla en una tarjeta blanca con sombra;
  - encabezados de tabla oscuros;
  - pestañas y pie de página a color.
- Imagen de portada hecha con los datos. Es un mapa oscuro con un punto brillante por municipio con hallazgos, del tamaño de sus hallazgos y en su centroide (ggplot2 + `geom_sf()`). No usamos fotos de internet: las fotos de búsquedas suelen mostrar a familias identificables y tienen derechos de autor.
- Tarjetas de cifras clave con íconos de Bootstrap (`<i class="bi bi-...">`, ya vienen con Quarto). Se acomodan con la rejilla de Quarto (`.grid`, `.g-col-*`).
- Frase destacada: el porcentaje de colectivos va en grande.
- Cajas de Quarto (callouts):
  - "muestra, no censo" (importante);
  - "un cero de fiscalía no es cero fosas" (advertencia);
  - "cómo leerlo", definiciones de TF-IDF, LDA y métricas (desplegables), límites y ética.
- Pestañas (`.panel-tabset`) para poner juntas la gráfica y su tabla.
- Pasos ilustrados: unas tarjetas con íconos muestran los pasos del NLP y el camino "de la nota al mapa".
- Gráficas interactivas con plotly: `ggplotly()`, como en la sesión 10. La función `interactiva()` del bloque de preparación recibe una gráfica de ggplot2 y su alto, y la regresa interactiva. Al pasar el mouse muestra la columna `text`, y quita la barra de botones de plotly.
- Colores validados para daltonismo con el validador de la guía de visualización:
  - quién encontró: naranja = colectivo, aguamarina = ciudadano, violeta = autoridad y gris = no se dice, en ese orden para las barras apiladas;
  - modelos: A azul, B naranja y C aguamarina;
  - brecha: violeta = fiscalía y naranja = prensa;
  - respuesta de la autoridad: rojo = respuesta negativa;
  - el gris queda solo para "no se sabe".

### Qué trae el reporte

- Portada y cifras clave, con el aviso de que es una muestra y no un censo.
- Mapa leaflet grande, que funciona al abrir el HTML con doble clic, sin servidor:
  - tamaño: `leaflet(height = 750)` le da 750 píxeles de alto. `#| column: page-left` lo extiende sobre el margen izquierdo; el derecho se deja libre porque ahí va el índice del reporte, que con `column: page` se encimaba sobre el control de capas. `fitBounds()` encuadra México sin importar el ancho de la pantalla;
  - mapa de calor por municipio (la capa prendida al abrir), como en la clase de mapas del profesor Bogdan:
    1. cuenta los hallazgos de cada municipio por su clave (`cve_mun`);
    2. los une al contorno de `municipios_inegi.geojson`, con el objeto sf a la izquierda (`inner_join()`, así solo se pintan los 201 municipios con hallazgos);
    3. arma 5 rangos con los cortes de Jenks (`classIntervals(style = "jenks")` de classInt);
    4. `colorBin("YlOrRd")` asigna un color a cada rango, de amarillo a rojo;
    5. `addPolygons()` dibuja los municipios. Al pasar el mouse, `highlightOptions()` resalta el municipio y una etiqueta HTML (`sprintf()` + `htmltools::HTML`) dice el municipio, el número de hallazgos y el % por colectivos;
    6. `addLegend()` pone la leyenda, que pertenece a la misma capa (`group`) y se apaga con ella;
  - fondo gris de Esri (`addProviderTiles(providers$Esri.WorldGrayCanvas)`). No se usa OpenStreetMap (`addTiles()`) porque bloquea con "403" los mapas abiertos desde un archivo, que no mandan la página de origen (*Referer*). Tampoco CARTO, que ahora responde "API KEY REQUIRED";
  - contornos de los estados del marco geoestadístico del INEGI (`estados_inegi.geojson`, con `addPolygons(fill = FALSE)`), siempre visibles y debajo de los círculos. Van dentro del HTML, así que el mapa se lee aunque el fondo no cargue;
  - un círculo por hallazgo en el centro de su municipio, con color según quién lo encontró. Los del mismo municipio se agrupan (`markerClusterOptions()`). Su leyenda va en la misma capa;
  - control de capas con tres capas:
    - "Mapa de calor (hallazgos por municipio)", prendida al abrir;
    - "Hallazgos (un punto por hallazgo)", apagada;
    - "% por colectivos (estado)", apagada.

    Los nombres se guardan una sola vez en variables (`capa_calor`, `capa_hallazgos`, `capa_estados`) y se reutilizan en las capas, en las leyendas, en el control y en `showGroup()`/`hideGroup()`, para que siempre coincidan;
  - ventanas con fecha, sitio, quién y respuesta. La liga solo aparece si es de la base revisada.
- Dos mapas de calor interactivos por estado, lado a lado (`.grid .column-page-left`):
  - hallazgos por estado;
  - hallazgos por cada 100 mil habitantes. La población se suma por estado desde `municipios_inegi.csv` (Censo 2020).

  Los hace la función `mapa_estados()` con leaflet, cortes de Jenks, `colorBin("YlOrRd")` y una etiqueta al pasar el mouse.

  Antes eran mapas fijos de ggplot2 + patchwork. Intentamos hacerlos interactivos con `ggplotly()`, pero plotly agrupa los estados por color y la etiqueta sale vacía. Por eso se usa leaflet, que ya funcionaba en el mapa grande.

  La tasa cambia el orden de los estados. Baja California Sur pasa al primer lugar (4.1 por 100 mil) y Sonora y Sinaloa suben.
- Gráficas interactivas (ggplot2 + `ggplotly()`):
  - hallazgos por mes, con área;
  - quién encuentra, en pestañas: total, por año y fuente (barras apiladas) y tabla;
  - qué hace la autoridad, con las respuestas negativas en rojo.
- Brecha fiscalía contra prensa en 2025, en dos pestañas:
  - una gráfica de "pesas": un punto violeta y uno naranja por estado, unidos por una línea; la etiqueta que sale al pasar el mouse avisa dónde la fiscalía dice 0 o no respondió;
  - la tabla.
- X en las mismas gráficas, como serie aparte (20 de noviembre de 2026). X va siempre en aguamarina (`color_x`), que pasó el validador de daltonismo junto al azul de la muestra y junto al violeta y el naranja de fiscalía y prensa. Nunca se suma a las cifras de la muestra:
  - cifras clave: dos tarjetas nuevas, con los hallazgos que solo aparecen en X y los que X confirmó;
  - mapa grande: capa nueva "Solo X (sin confirmar)", apagada al abrir, con puntos oscuros y borde aguamarina para no confundirlos con los de "ciudadano";
  - mapas por estado: un tercer mapa con los `solo_x` por estado, en verdes (`colores = "BuGn"` en `mapa_estados()`);
  - cuándo: una segunda línea, punteada y aguamarina, con los `solo_x` por mes (`hallazgos_solo_x` del panel);
  - quién encuentra y qué hace la autoridad: dos paneles en la misma gráfica (`facet_wrap()`), la muestra y "Solo X"; cada uno suma 100%. La pestaña por año y la tabla también traen las filas "Solo X";
  - brecha: un rombo aguamarina con los hallazgos de 2025 en los que participó X, junto a fiscalía y prensa, y una columna nueva en la tabla. X cuenta hallazgos, no fosas, y la gráfica lo dice;
  - NLP:
    - palabras y bigramas en dos paneles (medios y X);
    - pestaña nueva "Medios y X" con los tópicos por fuente;
    - comparación de modelos con un panel aparte para los posts de X, y curva ROC con una línea por conjunto;
  - metodología: la tabla de exactitud incluye la fila "post de X del mismo hallazgo".
- Sección "X como fuente extra" (noviembre de 2026):
  - qué es twitterapi.io y cómo se protege la privacidad;
  - cuántos hallazgos de X quedaron confirmados por un medio y cuántos son `solo_x`;
  - una tabla por estado que separa los hallazgos según el tipo de cuenta que los reportó (medios, instituciones, organizaciones y periodistas).

  Desde el bloque de preparación, `hallazgos` ya no trae los `solo_x` (`filter(fuente != "x")`), así que todas las cifras y gráficas de arriba siguen igual.
- Análisis de texto (NLP):
  - los pasos de NLP en tarjetas;
  - palabras, bigramas y TF-IDF por medio en pestañas;
  - los tópicos en pestañas: palabras de cada tópico, mapa de calor por estado, mapa de calor por año, cómo se eligió k y tabla;
  - el modelo C: comparación A/B/C en barras, curva ROC, validación cruzada contra la línea base y tablas.

  Todo es interactivo y se dibuja con los CSV que guardan 07 y 08 (cifras agregadas, sin texto).
- Metodología, validación, límites y ética. El camino "de la nota al mapa" va en 6 tarjetas.

### Notas del profesor (20 de noviembre de 2026)

Las atendimos punto por punto:

1. Autores. Los cuatro nombres y matrículas van en el encabezado (`author:`) y en el pie del reporte.
2. Pregunta, por qué importa y fuentes.
   - La pregunta de investigación va en un recuadro morado al principio (clase `.pregunta` en `estilos.scss`).
   - Le sigue la sección "Por qué importa": no hay registro nacional de fosas, fiscalías y prensa no coinciden y las familias buscan solas. Los datos salen de `contexto_opacidad.csv`.
   - En Metodología, "Fuentes de datos" es ahora una tabla. Dice qué aporta cada fuente, su periodo, cómo se obtiene y qué script la baja, e incluye X con twitterapi.io.
3. Zoom del mapa.
   - Ningún mapa sale de México. `leafletOptions(minZoom = 5, maxBoundsViscosity = 1)` no deja alejarse; en los mapas por estado, `minZoom` es 4.
   - `setMaxBounds()` no deja arrastrar el mapa fuera del país.
4. Leyenda de "% por colectivos". La capa de estados del mapa grande no tenía leyenda. Ahora tiene una, de 0% a 100% (`labelFormat(suffix = "%")`), que aparece y desaparece con la capa.
5. Línea de tendencia en "Cuándo".
   - Es una regresión lineal, `lm(hallazgos ~ fecha)`, dibujada en ciruela con `predict()`. La pendiente se multiplica por 365 para leerla por año: sube 4.1 hallazgos por mes cada año.
   - En promedio fueron 16.4 al mes en 2024, 24.2 en 2025 y 25.9 en 2026.
   - Una caja aclara que la subida puede ser más fosas, más búsquedas o más cobertura.
6. "Quién encuentra" de mayor a menor.
   - Las barras se ordenan con el porcentaje de la muestra: colectivo 44%, autoridad 29%, no lo dice 20%, ciudadano 7%. El panel de X y las barras apiladas usan el mismo orden, y la tabla se ordena por % de colectivos.
   - Pestaña nueva "Por estado": % por colectivos en cada estado con 10 hallazgos o más, de mayor a menor. Va de Tamaulipas (90%) a Tabasco (0%).
7. "Qué hace la autoridad" con colores que resaltan lo que interesa.
   - Rojo fuerte para las respuestas negativas y rojo claro para la tardía (acudió con retraso). Lo demás va en tonos apagados: azul grisáceo para "acudió y procesó" y gris claro para "no lo dice".
   - Las negativas van hasta arriba, con su cifra en negritas, y la leyenda va abajo para no encimarse.
   - Una frase destacada dice que 8% fueron negativas y 3% tardías.
   - La paleta pasó el validador de daltonismo en todas las parejas. Las cifras escritas en cada barra son la segunda pista.
8. Prensa contra fiscalía: ¿fosas o artículos? Revisamos la [nota metodológica de la Plataforma](https://plataformaciudadanadefosas.org/assets/Metodologia_PCDF_2025.pdf). Ninguna de las dos cifras cuenta artículos:
   - fiscalías y FGR: fosas clandestinas que reportan en solicitudes de transparencia (33 para 2025);
   - prensa: fosas reportadas en notas, con un rango bajo y alto porque los medios dan números distintos. Si la nota no dice cuántas, cuenta una. Solo entran hallazgos que publicaron dos o más medios;
   - nosotros: contamos hallazgos (un sitio en una fecha, que puede tener varias fosas), incluidos restos en superficie y crematorios.

   Una caja nueva en "Brecha" lo explica con una tabla.
9. Tópicos: qué es cada uno, por qué salió el T06 y por qué se usan.
   - Una caja dice por qué usamos modelado de tópicos:
     - es no supervisado;
     - descubre temas en vez de clasificar en categorías dadas;
     - muestra el sesgo de cada medio;
     - encuentra los casos que concentran cobertura;
     - ubica los posts de X en los mismos temas.
   - Otra caja explica LDA paso a paso: vocabulario, tabla nota × palabra, beta y gamma, cómo se eligió k y `posterior()`.
   - Pestaña nueva "Qué es cada tópico", con nombre, palabras, notas, estado y año principal, y por qué salió cada uno. La interpretación la escribimos a mano leyendo las palabras y los títulos de las notas más típicas, con los nombres de personas tapados.
   - La tabla guarda las 3 palabras principales de cada tópico del 20 de noviembre. Si 08 se vuelve a correr y cambian, el reporte avisa que hay que revisar la interpretación.
   - El T06 lo arma casi todo un caso de 2026: la desaparición de trabajadores de una mina en Concordia, Sinaloa, y el hallazgo de sus cuerpos en fosas de El Verde. Revista Espejo lo cubrió día a día, y las palabras *minero, mina, empresa* no salen en otras notas. El resto del T06 son notas de territorio (zona, agua, carretera).
   - Separamos los tópicos "de caso" (T06, T07 Rancho Izaguirre, T09 Ayotzinapa) de los que son "la voz de cada medio" (nota roja, forense, madres buscadoras, instituciones…).
10. Los modelos A, B y C.
    - Sección nueva (hoy se llama "Los cuatro modelos que probamos") con una tabla que compara qué es cada modelo, cómo decide, si aprende de ejemplos, qué predice, cómo se usa y cuánto acierta.
    - Dos tablas con las categorías de `quien_encontro` y `respuesta_autoridad`, que marcan cuáles son negativas.
    - Explica por qué las cifras usan A.
11. Cómo leer el modelo C. La caja se reescribió en cuatro partes:
    - qué predice (Y): sí o no, ¿lo encontró un colectivo?, con una probabilidad;
    - con qué (X): el TF-IDF de unas 500 raíces de palabras;
    - contra qué se compara: la etiqueta a mano, los modelos A y B y la línea base "siempre sí";
    - qué se lee: exactitud balanceada, AUC, sensibilidad y especificidad.

    Pestaña nueva "Qué palabras lee", con las 10 raíces que más suben y las 10 que más bajan la probabilidad de colectivo (`outputs/modelo_c_coeficientes.csv`, de 04).
12. Conclusiones. Sección nueva antes de Metodología:
    - cuatro tarjetas que contestan la pregunta (cuántos, dónde, quién, cómo respondió la autoridad), con cifras que se calculan solas;
    - lo que más pesa;
    - qué sigue.
13. Ética. Se actualizó la caja de ética: X ya se usa, con lista cerrada.
14. Guion de la presentación. `reporte/guion_presentacion.md` trae el discurso para unos 12 minutos en cuatro partes. Sigue este orden:
    1. por qué es un problema;
    2. cómo lo hicimos;
    3. dónde y cómo se muestra, dónde están los colectivos y qué hace la autoridad;
    4. conclusiones.

    Dice qué mostrar del reporte en cada diapositiva y trae las preguntas que nos pueden hacer, con sus respuestas. Sus cifras son de la corrida del 20 de noviembre de 2026.

### Claude Sonnet 5.5 en el reporte (24 de noviembre de 2026)

1. Modelo D:
   - la tabla "Los modelos A, B, C y D" suma la columna de D, con su resultado y las respuestas negativas que encontró cada modelo (`outputs/validacion_negativas.csv`);
   - el texto explica la regla con la que D se volvió la columna final;
   - la comparación sí/no y la tabla de validación de Metodología incluyen D, en color vino (#a3324a). Pasó el validador de daltonismo junto al azul, naranja y aguamarina de A, B y C.
2. Brecha:
   - la tabla trae una columna nueva, "Fosas en la muestra (nuevo)", con la regla de la Plataforma;
   - un párrafo da el total de 2025;
   - la caja "¿Qué cuenta cada cifra?" lo explica.
3. Mapa: cada hallazgo del scraper muestra la liga a su nota si 05c dijo que no trae nombres. Los puntos de X dicen qué opinó Claude de la pista.
4. X:
   - subsección nueva "Pistas de X revisadas por Claude", con la tabla de veredicto por confianza y el número de pistas sólidas;
   - la tabla por estado quedó bajo su propio encabezado.
5. Conclusiones, Metodología y Ética: dicen que las cifras usan D, que las fosas se cuentan como la Plataforma, qué revisiones hace Claude y que el texto se manda a la API.
6. Guion: `reporte/guion_presentacion.md` se rehízo con las cifras del 24 de noviembre.

#### Cómo cambiaron las cifras con el modelo D

Son cifras de la muestra, sin X:

| | 20 nov (A) | 24 nov con A | 24 nov con D |
| --- | --- | --- | --- |
| Hallazgos en la muestra | 748 | 763 | 680 |
| Del scraper | 486 | 501 | 418 |
| % por colectivos | 43.6 | 43.1 | 47.2 |
| % autoridad | 29.1 | 29.0 | 24.1 |
| % ciudadano o denuncia | 6.8 | - | 19.7 |
| % respuesta negativa | 8.3 | 8.4 | 7.6 |
| % acudió con retraso | 2.7 | 2.6 | 1.9 |
| Pistas solo de X | 1,343 | 1,347 | 1,128 |
| Confirmados por X | 89 | 89 | 72 |

- Por qué baja la muestra: D quitó las notas que no reportan un hallazgo concreto. En 05 las notas que cuentan un hallazgo pasaron de 3,940 a 3,357. Además, D dio la fecha real en 963 notas, y con fechas mejores algunos hallazgos se juntaron.
- "Ciudadano o denuncia" sube a 19.7%: D reconoce hallazgos de vecinos, trabajadores y denuncias anónimas que el diccionario mandaba a "autoridad" o "no lo dice".
- Fosas en 2025: la muestra suma 493 a 501, frente a 433 a 481 de la prensa de la Plataforma y 651 de las fiscalías.
- Ligas: 393 de los 418 hallazgos del scraper ya llevan liga publicable.
- Pistas de X: de 1,128, Claude marcó 863 como hallazgo nuevo (241 con confianza alta), 201 como seguimiento, 39 sin decidir, 24 sin hallazgo y 1 ficha.
- Gasto total con Claude el 24 de noviembre de 2026: USD 5.00.
  - piloto 0.09 y prueba 0.42;
  - corrida completa 2.62;
  - triage 0.03 y 0.51;
  - ligas 0.49;
  - privacidad 0.83.

  Con X fueron otros USD 0.71 (01e y 01d).

### Retroalimentación del 27 de noviembre de 2026

Se atendieron seis puntos:

1. "Qué tan bien funciona" se puede ordenar. La tabla de validación de Metodología ahora se hace con DT (`DT::datatable()`). Es un paquete que no habíamos usado: hace tablas HTML que se ordenan con un clic en el encabezado, se buscan y se paginan. Junta en una sola tabla la exactitud de A, B y D en cada variable (`validacion_modelo.csv`) y la exactitud balanceada de A, B, C y D en la pregunta de sí o no (`validacion_modelo_c.csv`). Abre ordenada de mayor a menor exactitud (`order = list(list(4, "desc"))`); otro clic la ordena de menor a mayor. `formatPercentage()` muestra la exactitud en %. Los textos de la tabla están en español (`language`).
2. Tarjeta por municipio en el mapa. Al dar clic en un municipio del mapa de calor sale una tarjeta con una tabla chica:
   - la arma `tarjeta_municipio()`, que pone cada dato en su lugar con `sprintf()`;
   - trae hallazgos, cuántos y qué % hicieron colectivos, cuántos la autoridad, respuestas negativas, fosas (mínimo y máximo), entre qué meses hubo hallazgos y pistas que solo salieron en X;
   - `por_municipio` se amplió para calcular todo eso, y se le unen las pistas de X por clave de municipio;
   - los estilos están en `estilos.scss` (`.tarjeta-mapa`);
   - las tarjetas se abren hacia arriba, así que en la frontera norte salían cortadas: el mapa no se podía mover porque el borde de `setMaxBounds()` medía casi lo mismo que la ventana. Ahora el borde deja aire al norte (43°), al oeste (-128°) y al este (-78°); `minZoom = 5` sigue sin dejar alejarse de México. `autoPanPaddingTopLeft` hace que la tarjeta no quede debajo de los botones de zoom. Lo probamos con Tijuana, Culiacán y Cancún.
   - Abajo del mapa hay una sección nueva, "Datos por municipio", con la misma información en una tabla de DT que se ordena y se busca.
3. Recomendaciones. Sección nueva después de Conclusiones, con las cifras calculadas en el bloque `recomendaciones-datos`:
   - `neg_estado`: estados con 10 hallazgos o más y 15% o más de respuestas negativas;
   - `fisc_cero`: fiscalías que dijeron cero fosas en 2025 donde la prensa sí registró;
   - `x_huecos`: estados con 9 pistas sólidas de X o más, y más pistas que hallazgos en la muestra. Los nombres largos del INEGI se acortan ("Veracruz de Ignacio de la Llave" queda como "Veracruz") y "México" se escribe "Estado de México";
   - `top_municipios`: los cinco municipios con más hallazgos.

   Hay un párrafo para cada quien: Global Fund for Women y quienes apoyan a los colectivos, colectivos y organizaciones, medios, autoridades, y para seguir con el proyecto. `juntar()` arma listas en español ("a, b y c").
4. "Por qué importa" más ordenado. Tres tarjetas con cifras (130 mil registros de personas desaparecidas tras la depuración de marzo de 2026, 72 mil cuerpos sin identificar según la ONU, y el registro de fosas que cubría 15 de 32 estados) y tres apartados: hay una crisis y no hay quien lleve la cuenta, las familias están llenando ese hueco, y lo que hicimos.
5. Por qué necesitamos un modelo. Al principio de la sección de NLP hay un apartado nuevo, "¿Por qué necesitamos un modelo?". Tiene cuatro tarjetas en orden (la nota, el modelo la lee, sale una fila de datos, se juntan y se cuentan), una nota de ejemplo inventada y una tabla con lo que contesta el modelo.
6. Presentación final. Son 18 diapositivas con notas del orador, que se descargan como PowerPoint. Las imágenes salen de `09_figuras_presentacion.R`. El guion (`reporte/guion_presentacion.md`) se rehízo para seguirlas una por una, en cuatro partes y unos 14 minutos.

### Retroalimentación del 30 de noviembre de 2026

Pidió cinco cosas. Esto es lo que se usó y dónde quedó cada una:

1. Ser muy específicos con las variables Y y X, y hacer un etiquetado manual si se usan otras variables.
   - Sección nueva "Variables: qué predecimos (Y) y con qué (X)" al principio de este documento: cada Y con sus valores, qué modelos la predicen, para qué sirve y de dónde sale su etiqueta hecha a mano; cada modelo con sus X y cómo las transforma; y las columnas que no son ni Y ni X.
   - En el reporte, sección nueva "Qué predecimos (Y) y con qué (X)", antes de "Los modelos que probamos".
   - Fosas, cuerpos y fecha ya tenían etiqueta hecha a mano en la base, pero no se medían. 07 los compara ahora (sección 1c, `outputs/validacion_cifras.csv`), y el resultado sale en la tabla "Qué tan bien funciona" del reporte.
   - `cuenta_hallazgo` y `habla_de_fosas` no tenían etiqueta. 07b arma una plantilla de 100 notas para etiquetarlas a mano, y 07 la evalúa cuando esté llena (sección 1d). Falta llenarla (ver Pendientes).
2. Revisar los criterios de investigación. Sección nueva "Criterios de investigación" en este documento y en la Metodología del reporte. 07 los revisa con cifras (sección 6, `outputs/criterios_revision.csv`): periodo, cuántas notas deja pasar cada paso, qué tan útil es cada término del filtro y qué pasa con la regla de 3 días si se cambia la ventana. Los criterios aguantan; lo que falta medir a mano es el filtro de 02.
3. Los costos: todavía no se hacen. Quedan en Pendientes.
4. Un modelo clásico de machine learning con vibe coding, como en clase. Script nuevo `04c_ml_clasico.R` (árbol, random forest, XGBoost, glmnet y stacking), con el prompt que usamos y lo que corregimos en la sección de 04c. Ninguno le ganaba al modelo C; con el vocabulario del 1 de diciembre de 2026, ninguno acierta más que decir siempre "sí". En el reporte está en la pestaña "Modelos clásicos (sesión 20)".
5. Correr el modelo con Opus 5.5, con un máximo de USD 30. 04b corre ahora el modelo E (Claude Opus 5.5) con un tope de gasto que detiene el script antes de pasarse. Costó USD 6.67. No cumplió la regla para reemplazar a D, así que queda como comparación (ver 04b).

Otros cambios: el reporte se volvió a generar, y en el README se agregaron 04c, 07b, el modelo E y los paquetes nuevos (`ranger`, `xgboost` y `stacks`). La plantilla de etiquetado (`data/raw/etiquetas/`) quedó en `.gitignore` porque trae ligas. La presentación se rehízo en 14 diapositivas, para 15 minutos, con lo nuevo (de dónde salen los datos, de la nota al hallazgo, variables Y y X, los diez modelos, qué tan confiables son los resultados y las fiscalías que dijeron cero). Va como anexo, fuera del proyecto. El guion no se actualizó.

### Retroalimentación del 1 de diciembre de 2026

Pidió separar la base revisada del scraper, medir mejor a D, revisar duplicados, lemas y tópicos, y armar el etiquetado manual. Lo trabajamos en once bloques, cada uno con su commit en el repositorio local. El detalle, con las cifras de antes y después, está en `outputs/cambios_retro.md`. En resumen:

1. Antes de cambiar nada, `10_revision_retro.R` revisó las 34 cifras de la retroalimentación. Todas coinciden.
2. "Quién encontró" se da por fuente: 65% de colectivos en la base revisada y de 36% a 46% en las notas que leyó el modelo. El 47% queda solo como total mezclado.
3. 07 calcula la métrica binaria de A, D y E con intervalos (bootstrap agrupado por hallazgo), compara D con A con McNemar y corrige el % de colectivos del scraper por la sensibilidad de D.
4. Se cambió "le ganó en las tres", se agregaron advertencias de cobertura, el límite del modelo B, el segundo revisor y el modelo C sin días, meses ni nombres propios (ahora es un resultado negativo).
5. 05 ya no encadena notas sin municipio, junta hallazgos con las mismas cifras (3 cuerpos o más) y saca los cuerpos de lo que se publica. Quedan 678 hallazgos.
6. 08 corrige errores de lemas (`data/raw/correcciones_lemas.csv`) y quita nombres propios y palabras raras del TF-IDF.
7. `08b_numero_topicos.R` revisa si k = 12 tiene sustento.
8. 07b arma 100 notas para etiquetar en cuatro archivos, y 07 ya tiene el código para evaluarlas.
9. 05 y 06 tienen validaciones con `stopifnot()`.
10. El guion tiene las frases nuevas y `reporte/cambios_presentacion.md` dice qué cambiar en cada diapositiva.

### Archivos de outputs/

`outputs/` guarda estos archivos:

- El modelo C (04): `modelo_c_coeficientes.csv`, el peso de cada raíz de palabra.
- Los modelos clásicos (04c): `ml_clasico_validacion_cruzada.csv`, `ml_clasico_comparacion.csv`, `ml_clasico_pesos_stack.csv` y `ml_clasico_importancia.csv`.
- La validación (07): `validacion_modelo.csv`, `validacion_negativas.csv`, `validacion_modelo_c.csv`, `validacion_cifras.csv`, `validacion_binaria.csv`, `validacion_d_vs_a.csv`, `correccion_colectivos.csv`, `validacion_estados.csv`, `criterios_revision.csv`, `modelo_c_curva_roc.csv`, `figuras/estados_muestra_vs_plataforma.png` y `figuras/modelo_c_curva_roc.png`. `validacion_etiquetado_manual.csv` sale vacía hasta que el equipo marque notas como revisadas (07b y 07c).
- Duplicados (05): `revision_duplicados.csv` (los 15 hallazgos con más notas y los pares con cifras repetidas, para revisar a mano) y `antes_despues_duplicados.csv` (hallazgos por estado y fuente antes y después de los cambios del 1 de diciembre de 2026).
- La revisión de la retroalimentación: `revision_retro.csv` (10) y `cambios_retro.md` (lo que cambió en cada bloque).
- El análisis de texto (08):
  - `texto_palabras_por_topico.csv` y `texto_topicos_por_nota.csv`;
  - los datos de cada gráfica: `texto_01_palabras_frecuentes.csv`, `texto_02_bigramas.csv`, `texto_03_tfidf_por_medio.csv`, `texto_04_perplejidad.csv`, `texto_06_topicos_por_estado.csv` y `texto_07_topicos_por_anio.csv`;
  - la revisión del número de tópicos (08b): `texto_09_metricas_k.csv`, `figuras/texto_09_metricas_k.png` y `texto_10_estabilidad_k12.csv`;
  - las figuras fijas `figuras/texto_01…07_*.png`, por si se necesitan fuera del reporte;
  - de X, aparte: `texto_01b_palabras_frecuentes_x.csv`, `texto_02b_bigramas_x.csv`, `texto_08_topicos_por_fuente.csv` y `figuras/texto_08_topicos_por_fuente.png`.
- Antes y después de X (07): `hallazgos_mapa_sin_x.csv`, `comparacion_x_estado.csv` y `comparacion_x_tipo_fuente.csv`.
- La presentación (09): `figuras/ppt_portada.png`, `ppt_tendencia.png`, `ppt_quien.png`, `ppt_colectivos_estado.png`, `ppt_autoridad.png` y `ppt_mapa_calor.png`.

Ningún mapa lleva coordenadas exactas: se usa el centroide o el contorno del municipio.

## Pendientes

1. Costos (todavía no se hacen; los pidió la retroalimentación del 30 de noviembre de 2026). La idea es juntar lo que cuesta correr y mantener el proyecto:
   - lo que ya está en las bitácoras: Claude (`data/processed/bitacora_claude.csv`, USD 13.05 al 2 de diciembre de 2026: 5.00 de Sonnet y 8.06 de Opus, de los que 1.39 son la propuesta de etiquetas de 07c) y X (`data/raw/x/bitacora_descargas.csv`);
   - cuánto costaría cada actualización mensual (solo lo nuevo de 01d, 01f, 04b, 05b y 05c);
   - el costo de usar Opus en lugar de Sonnet (el doble);
   - lo que no se paga en dinero pero cuesta: horas del equipo, la computadora para el LLM local y el etiquetado manual.
2. Revisar las propuestas de los cuatro archivos de etiquetado (`data/raw/etiquetas/etiquetado_1.csv` a `_4.csv`, ver 07b y 07c), marcar `revisado = si` y correr 07: mide cuántos hallazgos reales tiran la regla de 03 y el modelo D, la sensibilidad de D en notas del scraper (y con ella vuelve a corregir el % de colectivos) y qué tanto coinciden fosas, cuerpos y fecha. Después se puede borrar `etiquetado_manual.csv`, la plantilla anterior.
6. Revisar a mano `outputs/revision_duplicados.csv`: los 15 hallazgos con más notas y los pares con cifras repetidas que no se juntaron (los de 1 o 2 cuerpos).
7. 45 pistas de X quedaron sin veredicto del triage, porque al no encadenar las notas sin municipio cambiaron de posts. Se revisan la próxima vez que se corra 05b (con la API de Anthropic).
3. Si se quiere mejorar el modelo C y los modelos clásicos: más notas etiquetadas, o entrenar con las etiquetas de D en los posts de X.
4. Si se vuelve a correr 08, revisar la interpretación de los tópicos (el reporte avisa si cambian).
5. El guion (`reporte/guion_presentacion.md`) sigue la presentación anterior de 18 diapositivas. La presentación nueva, de 14 diapositivas para exponer en 15 minutos, está fuera del proyecto como anexo (`Presentación - Quién encuentra las fosas en México.pptx`, junto a la carpeta del proyecto).
