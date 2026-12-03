# Cambios para la presentación (retroalimentación del 1 de diciembre de 2026)

Numeración del PowerPoint actual, de 14 diapositivas. Las cifras son de la corrida del 1 de diciembre de 2026 (después de los cambios en duplicados). Los cambios en PowerPoint los hace el equipo a mano.

## Diapositiva 7. Qué modelo lee mejor las notas

**Texto actual:**
> Usamos D (Claude Sonnet 5.5). Un modelo de lenguaje grande que lee la nota completa y contesta con categorías fijas. Antes de correrlo fijamos la regla: ganarle al diccionario en quién (61% contra 53%), en la respuesta (63% contra 50%) y en las negativas (12 contra 8 de 31). Ganó en las tres. Leer todo costó unos 3 dólares.

**Texto nuevo:**
> Usamos D (Claude Sonnet 5.5). Un modelo de lenguaje grande que lee la nota completa y contesta con categorías fijas. Antes de correrlo fijamos la regla: ganarle al diccionario en quién, en la respuesta y en las negativas. Gana con claridad en la respuesta (63% contra 50%, p = 0.012). En quién va adelante (61% contra 53%), pero con 123 notas esa diferencia todavía puede ser suerte (p = 0.089). En negativas, 12 contra 8 de 31. Leer todo costó unos 3 dólares.

**Gráfica (exactitud balanceada, 41 notas de prueba), valores nuevos:** D. Claude Sonnet 5.5, 84%; E. Claude Opus 5.5, 78%; A. Diccionario de reglas, 72%; Árbol de decisión, 61%; Regresión regularizada, 61%; B. Modelo de lenguaje local, 56%; C. Regresión logística, 56%; Random forest, 56%; XGBoost, 55%; Ensamble de modelos, 45%. (C bajó de 72% a 56% porque le quitamos días, meses y nombres propios a su vocabulario.)

**Texto actual del tercer punto:**
> Los modelos vistos en clase no funcionaron como esperábamos. Árbol de decisión, random forest, XGBoost y un ensamble: con 99 notas etiquetadas para entrenar se aprenden detalles que no se repiten en otras notas.

**Texto nuevo:**
> Los modelos vistos en clase no funcionaron como esperábamos. Ni la regresión logística ni los modelos de árboles aciertan más que contestar siempre que sí: con 99 notas etiquetadas para entrenar se aprenden detalles que no se repiten en otras notas.

## Diapositiva 9. Cuántos y dónde

**Título actual:** 680 hallazgos desde 2024, en los 32 estados
**Título nuevo:** 678 hallazgos desde 2024, en los 32 estados

**Texto actual:**
> 61% de los hallazgos está en 5 estados: Baja California, Michoacán, Sonora, Sinaloa y Guanajuato
>
> Los municipios con más: Tijuana (56), Hermosillo (37) y Ensenada (30).
>
> Se concentra en el noroeste en parte porque ahí están los medios que leemos. Un estado sin hallazgos en el mapa no es un estado sin fosas.

**Texto nuevo:**
> 61% de los hallazgos está en 5 estados: Baja California, Michoacán, Sonora, Sinaloa y Guanajuato
>
> Los municipios con más: Tijuana (55), Hermosillo (37) y Ensenada (30).
>
> Ojo: 4 de esos 5 estados son sede de uno de nuestros medios (Zeta Tijuana, La Voz de Michoacán, Proyecto Puente y Revista Espejo), y solo 21 de los 416 hallazgos de las notas salen en dos o más medios. El mapa también mide dónde leemos. Un estado sin hallazgos no es un estado sin fosas.

**Gráfica de tendencia:** los valores por mes cambian poco (el panel se volvió a calcular); el título se queda igual ("la tendencia sube 3 cada año").

## Diapositiva 10. Quién encontró el sitio

**Título actual:** Las familias hicieron casi la mitad
**Título nuevo:** Las familias encuentran más que la autoridad

**Gráfica izquierda actual:** una sola barra por grupo (colectivos 47%, autoridad 24%, vecinos 20%, no lo dice 9%).
**Gráfica izquierda nueva:** dos series, una por fuente.

| Quién encontró | Base revisada a mano | Notas que leyó el modelo |
| --- | --- | --- |
| Colectivos de familias | 65% | 36% (hasta 46% corregido) |
| Autoridad | 19% | 27% |
| Vecinos o denuncia | 10% | 26% |
| La nota no lo dice | 6% | 11% |

**Gráfica derecha:** agregar a cada estado su número de hallazgos y qué parte viene del modelo: Tamaulipas (29; 28% del modelo), Baja California Sur (29; 55%), Jalisco (27; 41%), Sonora (78; 68%), Michoacán (98; 88%), Chihuahua (20; 35%), Veracruz (14; 57%). Chihuahua ahora tiene 20 hallazgos (antes 21) y sigue en 10%.

**Texto actual:**
> Las familias hicieron el doble que la autoridad sola (24%). Donde menos aparecen, la prensa local cuenta sobre todo hallazgos de la policía o de vecinos.

**Texto nuevo:**
> En la base revisada, los colectivos hicieron el 65% y la autoridad sola el 19%. En las notas del modelo, entre 36% y 46%: el modelo deja pasar algunos colectivos. Juntas dan 47%, pero ese total depende de cuántas notas bajemos de cada fuente. Ojo con Michoacán: el 88% de sus 98 hallazgos viene del modelo (58% de colectivos en su base, 12% en el modelo).

## Diapositiva 11. La autoridad respondió mal en 8 de cada 100

**Texto actual:**
> Es un mínimo. Lo negativo casi nunca cabe en una nota corta. Donde más pasa: Ciudad de México (26%), Jalisco (22%) y Tamaulipas (17%).

**Texto nuevo:**
> Es un mínimo. Lo negativo casi nunca cabe en una nota corta, y el modelo encuentra 12 de 31 respuestas negativas (39%). Donde más pasa: Ciudad de México (19 hallazgos, 26%), Jalisco (27 hallazgos, 22%) y Tamaulipas (29 hallazgos, 17%).

## Diapositiva 13. Las respuestas a nuestras preguntas

**¿Cuántos?, texto actual:**
> 680 / hallazgos de enero de 2024 a noviembre de 2026, y van en aumento. Aparte, 1,128 pistas sin confirmar en X.

**Texto nuevo:**
> 678 / hallazgos de enero de 2024 a noviembre de 2026. La tendencia sube, pero puede ser más fosas, más búsquedas o más notas. Aparte, 1,152 pistas sin confirmar en X.

**¿Dónde?, texto actual:**
> 61% / en Baja California, Michoacán, Sonora, Sinaloa y Guanajuato. Tijuana es el municipio con más.

**Texto nuevo:**
> 61% / en Baja California, Michoacán, Sonora, Sinaloa y Guanajuato. Cuatro de esos cinco son sede de nuestros medios.

**¿Quién?, texto actual:**
> 47% / los hicieron colectivos de familias, solos o con la autoridad: el doble que la autoridad sola (24%).

**Texto nuevo:**
> 65% / en la base revisada los hicieron colectivos de familias, solos o con la autoridad. En las notas del modelo, entre 36% y 46%. En las dos fuentes, más que la autoridad sola.

**¿Cómo respondió la autoridad?, texto actual:**
> 8% / con una respuesta negativa, sobre todo minimizar o negar el hallazgo. Es un mínimo.

**Texto nuevo:**
> 8% / con una respuesta negativa, sobre todo minimizar o negar el hallazgo. Es un mínimo: el modelo encuentra 12 de 31 negativas.

## Diapositiva 14. Qué sigue

**Recomendaciones, texto actual:**
> - Volver a publicar el registro nacional de fosas, por municipio y al día.
> - Apoyar a los colectivos donde cargan con la búsqueda: Tamaulipas, Baja California Sur, Jalisco y Sonora.
> - Usar las diferencias con las fiscalías para pedir información y exigir que se registre cada hallazgo.
> - Confirmar en medios las 1,128 pistas que solo aparecieron en X.

**Texto nuevo (pistas para revisar, no prioridades):**
> - Volver a publicar el registro nacional de fosas, por municipio y al día.
> - Preguntar a los colectivos qué apoyo les hace falta donde la autoridad respondió mal más seguido: Ciudad de México (19 hallazgos), Jalisco (27) y Tamaulipas (29).
> - Usar las diferencias con las fiscalías para pedir información: 16 fiscalías no reportaron fosas en 2025 donde la prensa sí registró.
> - Confirmar en medios las 1,152 pistas que solo aparecieron en X, empezando por Puebla (39 pistas sólidas contra 5 hallazgos en la muestra).

**Lo que hay que tener en cuenta, agregar:**
> - Las cifras por estado mezclan la base revisada y lo que leyó el modelo, en proporciones muy distintas.

## Otras cifras que cambiaron

- Diapositiva 5 (De la nota al hallazgo): "Hallazgos nuevos, sin repetir" pasa de 418 a 416, y el total de "+ 262 de la base = 680 hallazgos" pasa a 678.
- Diapositiva 8 (Qué tan confiables): sin cambios.
