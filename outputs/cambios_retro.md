# Cambios por la retroalimentación del 1 de diciembre de 2026

Aquí está lo que cambiamos en cada bloque, cómo se movieron las cifras principales y lo que quedó pendiente. Cada bloque tiene su commit en el repositorio local (`git log` los muestra en orden). No llamamos ninguna API de pago: todo se hizo con los datos y las salidas que ya existían.

## Cifras principales, antes y después

| Cifra | Antes | Después | Por qué cambió |
| --- | --- | --- | --- |
| Hallazgos desde 2024 | 680 | 678 | Bloque 5: reglas nuevas de duplicados |
| De la base revisada a mano | 262 | 262 | No cambia |
| Del scraper (notas de los siete medios) | 418 | 416 | Bloque 5 |
| Pistas que solo salen en X (aparte, no se suman) | 1,128 | 1,152 | Bloque 5: las notas sin municipio ya no se encadenan |
| Pistas sólidas de X (según el triage) | 241 | 238 | Bloque 5: 45 pistas cambiaron de posts y quedaron sin veredicto |
| % de colectivos en la base | 65.3% | 65.3% | No cambia |
| % de colectivos en el scraper | 35.9% | 36.1%, con un rango de 36.1% a 45.7% si se corrige por lo que se le escapa a D | Bloques 3 y 5 |
| % de colectivos, todo junto | 47.2% (cifra principal) | 47.3% (solo como total mezclado) | Bloque 2: ya no es la cifra principal |
| % con respuesta negativa de la autoridad | 7.6% | 7.7% | Bloque 5. Ahora dice que D encuentra 12 de 31 negativas (39%) |
| Fosas en 2025 (rango) | 493 a 501 | 493 a 501 | No cambia |
| Modelo C, exactitud balanceada en la prueba | 0.72 | 0.56 | Bloque 4: sin días, meses ni nombres propios |
| Modelo C, AUC en la prueba | 0.82 | 0.65 | Bloque 4 |

## Bloque 0. Punto de partida y reproducibilidad

- Hicimos `git init` sin remoto y el commit "Estado antes de la retro". Los commits usan una identidad local del repositorio, sin correos personales.
- `.gitignore` deja fuera `.Renviron`, `.Rhistory`, `.RData`, `.Rproj.user/`, `data/raw/` y los archivos con texto completo de notas o posts (`data/processed/notas*.csv`, `hallazgos.csv`, `revision_ligas.csv` y `outputs/hallazgos_mapa_sin_x.csv`). La única excepción en `data/raw/` es `correcciones_lemas.csv` (bloque 6), que no trae texto de notas.
- `renv.lock` registra las versiones de los paquetes con `renv::snapshot(type = "implicit")`, sin activar renv en el proyecto ni reinstalar nada. Eran 203; al final lo volvimos a generar para sumar ldatuning y sus dependencias (bloque 7), y quedaron 208. El README explica cómo usarlo con `renv::restore()`.

## Bloque 1. Verificar las cifras del profesor

- `scripts/10_revision_retro.R` calcula las 34 cifras de la retroalimentación con los datos de antes de cualquier cambio y guarda `outputs/revision_retro.csv`.
- Las 34 coinciden.
- En el modelo C, el 0.757 de validación cruzada era al mismo tiempo la exactitud y el AUC (las dos valían 0.757). El profesor citó la exactitud y el reporte el AUC; las dos eran correctas.

## Bloque 2. Separar la base verificada del scraper

- La tarjeta de cifras clave y "Quién encuentra las fosas" ahora dan dos cifras: 65% en la base revisada a mano y, en las notas que leyó el modelo, un rango de 36% a 46%, con 36% como mínimo.
- El 47% se queda solo como total mezclado, con la aclaración de que depende de cuántas notas se bajen de cada fuente.
- La pestaña "Total" tiene tres paneles: base revisada, notas del modelo y solo X.
- En "Por estado", cada estado dice cuántos hallazgos tiene y qué parte viene del modelo. Hay una tabla y el ejemplo de Michoacán: 98 hallazgos, el 88% del modelo, con 58% de colectivos en su base y 12% en lo que leyó el modelo.
- Ajustamos las conclusiones y las recomendaciones.

## Bloque 3. Métrica binaria, intervalos y corrección

En `07_validacion.R`, sección 1e. Los intervalos son del 95%, con bootstrap agrupado por hallazgo (`rsample::group_bootstraps()`, 1,000 repeticiones, semilla 2026), porque varias notas son del mismo hallazgo y no son independientes.

- Métrica binaria (colectivo sí o no) en las 123 notas de 56 hallazgos. Se guarda en `validacion_binaria.csv`. D tiene:
  - precisión 75 de 75 (1.00);
  - sensibilidad 75 de 95 (0.79, de 0.63 a 0.93);
  - especificidad 28 de 28;
  - exactitud 103 de 123 (0.84, de 0.70 a 0.95).

  A y E también están en el archivo.
- D contra A (`validacion_d_vs_a.csv`):
  - En quién encontró, D acierta 75 y A 65 (McNemar p = 0.089). La diferencia por hallazgo es de 8 puntos, de 0 a 17.
  - En la respuesta, D acierta 78 y A 61 (p = 0.012). La diferencia es de 14 puntos, de 4 a 24.
- Corrección del % de colectivos del scraper (`correccion_colectivos.csv`): 36.1% ÷ 0.789 = 45.7%, de 38.7% a 57.0%. En el reporte va como rango, de 36% a 46%, nunca como cifra nueva.
- Descomposición: de los 29 puntos entre base y scraper, unos 10 los explica el modelo (de 3 a 21) y unos 20 la fuente (de 8 a 27).
- Junto al 8% de negativas dice que D encuentra 12 de 31 (39%).
- Todo esto está en la tabla "Qué tan bien funciona" y en la sección del modelo D.
- Un cambio en la redacción que pedía la retro: la sensibilidad no se midió en "reportajes largos". Se midió en notas de los siete medios que cuentan los mismos hallazgos que la base, que son los casos mejor documentados. Así lo dice el reporte. Con las notas del scraper se vuelve a medir en el bloque 8.

## Bloque 4. Redacción y huecos chicos

- "Le ganó en las tres" se cambió en el reporte, el README, el guion y `explicacion_general.md`. La frase nueva: D gana con claridad en la respuesta (p = 0.012); en quién encontró va en la misma dirección, pero no alcanza significancia con 123 notas (p = 0.089).
- Cobertura:
  - Pusimos advertencias junto al mapa, junto al 61% en cinco estados y junto a la tendencia (puede ser más fosas, más búsquedas o más notas).
  - Verificamos las sedes: Zeta Tijuana en Baja California, La Voz de Michoacán en Michoacán, Proyecto Puente en Sonora, Revista Espejo en Sinaloa y Zona Docs en Jalisco. Cuatro de los cinco estados con más hallazgos son sede de uno de los siete medios.
  - Solo 21 de los 416 hallazgos del scraper salen en dos o más medios.
- Las recomendaciones ahora son pistas para revisar, cada una con el número de hallazgos que la respalda.
- Agregamos el límite del modelo B: lee 250 palabras con instrucciones cortas, mientras D lee la nota completa.
- Segundo revisor: solo marcó cada fila como bien o mal, así que no hay dos etiquetas que comparar y no se puede calcular kappa. El reporte da el 86% (43 de 50) y explica por qué no hay kappa.
- Modelo C:
  - En `04_clasificacion.R` y `04c_ml_clasico.R` quitamos del vocabulario los días, los meses y los nombres propios. Para eso, las raíces se quedan solo si vienen de un lema de udpipe que es palabra común.
  - C bajó de 0.72 a 0.56 de exactitud balanceada en la prueba y de 0.82 a 0.65 de AUC.
  - Ahora el reporte lo presenta como un resultado negativo: ordena mejor que el azar, pero no acierta más que contestar siempre "sí".
  - Los modelos de 04c tampoco mejoran en la prueba: árbol 0.61, glmnet afinado 0.61, random forest 0.56, XGBoost 0.55 y ensamble 0.45.

## Bloque 5. Duplicados y cuerpos

En `05_duplicados.R`.

- Revisión manual: `outputs/revision_duplicados.csv` trae los 15 hallazgos con más notas y 40 filas de hallazgos del mismo municipio, a 30 días o menos, con las mismas cifras.
- Las notas sin municipio ya no se encadenan. Se agrupan por estado con una ventana fija de 3 días desde la primera nota. El grupo de CDMX sin municipio sigue con 41 notas, pero ya no es una cadena. Son 1 nota de medio y 40 posts de X, todos del 30 de abril al 3 de mayo de 2024, dentro de la ventana: es un solo caso con muchos posts. Sin contar X, ningún hallazgo sin municipio tiene más de 2 notas.
- Cifras repetidas: se juntan dos hallazgos del mismo municipio, a 30 días o menos y con las mismas cifras, solo si tienen 3 cuerpos o más. Con la regla tal cual se juntaban 16 hallazgos de un cuerpo cada uno, que en general son casos distintos. Lo decidimos con el equipo.
- Antes y después: 680 a 678 hallazgos; base 262 igual, scraper 418 a 416, solo X 1,128 a 1,152. Por estado está en `outputs/antes_despues_duplicados.csv`. La prueba de la ventana de días (2, 3, 5 y 7) no cambió.
- Cuerpos: se quitaron de `data/final/` (mapa y panel) y de todo lo que se publica. Se quedan en `data/processed/` con un comentario en 05: no son confiables porque mezclan cifras acumuladas, como el registro de Iztapalapa con 2,700.
- Arreglo extra: al renumerar los hallazgos, los veredictos del triage de X se cruzaban por id y se movían de pista. Ahora se cruzan por las ligas de los posts, en 06 y en 05b. Quedaron 238 pistas sólidas y 45 sin veredicto. Las 45 son pistas sin municipio que cambiaron de posts.
- Corrimos 05, 06, 07 y 09.

## Bloque 6. Lematización y TF-IDF

En `08_analisis_texto.R`.

- `data/raw/correcciones_lemas.csv` tiene dos columnas, `lema_malo` y `lema_bueno`, y se aplica justo después de leer los lemas de udpipe.
  - Corrige "foso", "narcofoso", "respeter" y "clandestino". Con eso, "fosa clandestina" es un solo bigrama, con 322 notas.
  - Corrige también "localizado", "reitero" y "periciales", que salieron al revisar las palabras y los bigramas de las gráficas.
  - Efecto secundario: en los posts de X, "crematorio clandestino" sale como "crematorio clandestina". El reporte lo explica.
  - `.gitignore` deja subir este archivo, que es lo único de `data/raw/` que va al repositorio.
- TF-IDF por medio:
  - Solo entran las palabras que el medio usa en 5 notas o más.
  - Se quitan las que van con mayúscula a media frase en más de la mitad de las veces, que suelen ser nombres propios. En esta corrida fueron "batallón", "columnista", "tomo", "huerta", "marina", "cuesta", "semefos", "hindú" y "semanario".
- Los tópicos cambiaron.
  - Además de las correcciones, entraron 42 notas de noviembre de 2026 que la corrida anterior de 08 no tenía: de 1,925 a 1,967 notas.
  - De los 12 tópicos anteriores, 10 tienen pareja en los nuevos (comparten 5 o más de sus 10 palabras principales), pero todos cambiaron de número.
  - Desaparecieron el de los mineros de Concordia y el de familias frente a comisiones. Salieron uno de hallazgos en campo (381 notas) y otro de testimonios (23).
  - Lo consultamos con el equipo y decidimos usar los tópicos nuevos. Reescribimos los 12 nombres y explicaciones, el recuadro sobre Concordia, la conclusión que lo mencionaba, el guion y la sección de 08 en `explicacion_general.md`.

## Bloque 7. Número de tópicos

- `scripts/08b_numero_topicos.R` es nuevo. Va aparte de 08 porque tarda más de una hora y no es parte de la corrida mensual.
  - Arma la misma matriz de 08 y corre `ldatuning::FindTopicsNumber()` de k = 4 a 20 con CaoJuan2009, Arun2010 y Deveaud2014.
  - Guarda `outputs/texto_09_metricas_k.csv` y su gráfica.
- Las métricas no apoyan un k entre 10 y 14. CaoJuan2009 sale mejor con k = 17, y Arun2010 y Deveaud2014 siguen mejorando hasta k = 20, el máximo que probamos.
- Estabilidad: entrenamos k = 12 con las semillas 2026, 1 y 2, y emparejamos los tópicos por sus 10 palabras principales (`outputs/texto_10_estabilidad_k12.csv`).
  - Se repiten 7 de 12, es decir, comparten 5 o más palabras con un tópico de cada una de las otras dos corridas.
  - No se repiten Rancho Izaguirre, crónica y memoria, cifras y leyes, crimen organizado y testimonios.
- No cambiamos k. Lo consultamos con el equipo y decidimos quedarnos con 12 y decirlo en el reporte.
  - La pestaña "Cómo se eligió k" ahora tiene la gráfica de las tres métricas, la estabilidad y por qué nos quedamos con 12: se pueden leer y nombrar.
  - La tabla de interpretación tiene una columna que dice qué tópicos se repiten con otras semillas.
- ldatuning ya no está en CRAN para R 4.6. Lo instalamos de su archivo histórico (1.0.2), junto con su dependencia Rmpfr.


## Bloque 8. Plantilla de etiquetado

- `07b_plantilla_etiquetado.R` saca 100 notas del scraper con semilla 2026:
  - 40 descartadas por la regla de 03 (de 1,103);
  - 30 descartadas por D (de 113);
  - 30 aceptadas, una por hallazgo.
- Las revuelve y las reparte en `data/raw/etiquetas/etiquetado_1.csv` a `etiquetado_4.csv`, de 25 cada uno. No dicen de qué grupo salió la nota ni qué contestó el modelo.
- La clave para saber el grupo está aparte, en `data/processed/etiquetado_muestra.csv`.
- En `07_validacion.R`, la sección 1d ya está lista. Cuando los archivos estén llenos, calcula:
  - cuántos hallazgos reales tira cada filtro, extrapolado a las 1,103 y 113 notas, con intervalos de `binom.test()`;
  - la sensibilidad de D en notas del scraper y, con ella, otra vez la corrección del % de colectivos;
  - qué tanto coinciden fosas, cuerpos y fecha.
- Mientras estén vacíos, `validacion_etiquetado_manual.csv` sale vacía y el reporte dice "pendiente". Lo probamos con etiquetas inventadas y después regresamos los archivos a como estaban.

## Bloque 9. Validaciones básicas

`stopifnot()` en 05 y 06. Revisan que:

- el id de hallazgo no se repita;
- no haya hallazgos antes de 2024;
- base + scraper = total;
- los porcentajes de quién encontró y de la respuesta sumen 100;
- `data/final/` no tenga columnas de nombres, texto, ligas sin revisar ni cuerpos;
- las únicas coordenadas sean `lon` y `lat` y sean iguales al centroide del municipio del INEGI.

## Bloque 10. Guion y presentación

- `reporte/guion_presentacion.md` tiene las frases nuevas: 65% y 36% a 46% en lugar de 47%, D contra A con sus p, la tendencia con su advertencia, el 61% con las sedes, Michoacán y los estados con su número de hallazgos, y las recomendaciones como pistas. También se actualizaron 678 hallazgos, 1,152 pistas de X y 0.56 del modelo C.
- `reporte/cambios_presentacion.md` tiene el texto actual y el nuevo de las diapositivas 7, 9, 10, 11, 13 y 14, más los valores nuevos de las gráficas que cambian. El PowerPoint no se tocó.
- `09_figuras_presentacion.R` se volvió a correr.

## Revisión final

- `reporte.qmd` se renderiza sin errores. El mapa carga y las cifras en línea salen, sin NA.
- Revisamos el texto nuevo del reporte y pasamos a código en línea las cifras que habían quedado escritas a mano: las 41 notas de prueba, las 1,000 repeticiones del bootstrap, el diseño del etiquetado (100, 40, 30, 30 y 4 archivos de 25), las reglas de duplicados (3 y 30 días, 3 cuerpos) y el número de hallazgos del crematorio de Juárez. Las reglas se definen una sola vez al principio del reporte, con un comentario que dice de qué script salen.
- Corregimos una frase de la Metodología que decía que el crematorio de Ciudad Juárez ya no salía tres veces. Sí sigue saliendo así (ver Pendiente).

## Después de la retro: propuesta de etiquetas (2 de diciembre de 2026)

No alcanzaba el tiempo para etiquetar las 100 notas desde cero. Ahora el modelo E (Claude Opus 5.5) propone la etiqueta de cada nota y el equipo la revisa.

- `07c_propuesta_etiquetas.R` (nuevo) le manda cada nota a E con las mismas reglas que sigue el equipo. Guarda la propuesta en `data/processed/etiquetado_propuesta.csv` y la escribe en los cuatro archivos, con una columna nueva, `revisado`. Costó USD 1.39.
- Usamos E y no D porque D es el modelo que se está midiendo.
- 07 solo cuenta las filas con `revisado = si` y dice cuántas propuestas corrigió el equipo. Lo que E propone y nadie revisa no entra a ninguna cifra.
- El reporte lo dice así, con dos límites: ver la propuesta antes de leer la nota puede hacer que la aceptemos aunque tengamos dudas (sesgo de anclaje), y E y D son de la misma empresa, así que pueden fallar en las mismas notas.
- La frase del reporte sobre lo que costó leer todo con E ahora cuenta solo las corridas de 04b.

## Pendiente

- Revisar las propuestas de las 100 notas (`data/raw/etiquetas/etiquetado_1.csv` a `_4.csv`): leer cada nota en su liga, corregir lo que esté mal, poner `si` en `revisado` y correr 07. Hasta entonces la sensibilidad de D en el scraper y lo que tiran los filtros siguen sin medirse.
- Revisar a mano `outputs/revision_duplicados.csv`. El crematorio de Ciudad Juárez sigue saliendo como 3 hallazgos: dos dicen 386 cuerpos pero están a 49 días, y el de en medio dice 383. La regla de cifras iguales no los junta.
- Las 45 pistas de X sin veredicto se revisan la próxima vez que se corra 05b, que usa la API.
- `data/raw/etiquetas/etiquetado_manual.csv`, la plantilla anterior, sigue en la carpeta. 07 ya no la lee.

## Lo que decidimos no hacer

- Entrenar el modelo C con las etiquetas de D. C aprendería también los errores de D, por ejemplo los colectivos que D deja pasar, y no tendríamos con qué medirlo por separado.
- Volver a correr el modelo B con la nota completa. Basta con declararlo como límite: B ya no es la columna final y la comparación con D se presenta como no pareja.
