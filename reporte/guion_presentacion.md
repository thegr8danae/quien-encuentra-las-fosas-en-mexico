# Guion de la presentación: ¿Quién encuentra las fosas en México?

Reto de Ciencia de Datos 2 con Global Fund for Women.

Equipo: Danae Jiménez Ramírez (A01660996), Mauricio Sepulveda Soto (A01773731), Salvador Gutiérrez Solorio (A01662403) y Oscar Verdugo Carranza (A01742141).

Archivo: `Presentación - Quién encuentra las fosas en México v2.pptx`, en la carpeta de arriba del proyecto. Son 17 diapositivas en cuatro partes; cada parte la puede presentar una persona del equipo.

Duración: unos 14 minutos y 20 segundos, más preguntas. Queda poco margen para los 15 minutos. Si vamos atrasados, la diapositiva 9 (Sonnet contra Opus) y la 15 (fiscalías contra prensa) se pueden decir en 30 segundos cada una: basta con la idea del título.

| Parte | Diapositivas | Tiempo |
|---|---|---|
| 1. Por qué importa | 1 a 3 | 1:50 |
| 2. Cómo lo hicimos | 4 a 10 | 6:10 |
| 3. Lo que encontramos | 11 a 15 | 4:50 |
| 4. Qué concluimos y qué recomendamos | 16 y 17 | 1:30 |
| **Total** | **17** | **14:20** |

Las cifras son de la corrida del 1 de diciembre de 2026, con el modelo D (Claude Sonnet 5.5). Si se vuelve a correr el proyecto antes de presentar, hay que revisarlas contra el reporte (`reporte/reporte.html`). Cada vez que digamos un porcentaje hay que recordar que es de una muestra de lo que publicó la prensa, no de todas las fosas del país.

Lo que va abajo de "Qué decir" sigue las notas del orador de cada diapositiva, a veces con un poco más de detalle. No hay que leerlo palabra por palabra.

---

## Parte 1: Por qué importa (1 minuto 50 segundos)

### Diapositiva 1. Portada (20 segundos)

**En pantalla:** el mapa oscuro de México con un punto por municipio, el título y nuestros nombres.

**Qué decir:**
> Somos el equipo de ¿Quién encuentra las fosas en México? Cada punto de este mapa es un municipio donde, desde 2024, se reportó al menos un hallazgo de fosas o restos humanos. El punto va en el centro del municipio, nunca en el lugar exacto.

### Diapositiva 2. No hay quien lleve la cuenta (45 segundos)

**En pantalla:** tres cifras: 130 mil, 72 mil y 15 de 32.

**Qué decir:**
> La ley obliga a México a tener un registro nacional de fosas, pero hoy no se puede consultar: el último cubría 15 de los 32 estados y en 2025 lo quitaron del portal. Mientras tanto hay unas 130 mil personas desaparecidas y 72 mil cuerpos sin identificar, y los colectivos de familias buscan por su cuenta. Si queremos saber dónde aparecen las fosas y quién las encuentra, la información está en la prensa, no en una base oficial.

### Diapositiva 3. Qué queríamos saber y para qué (45 segundos)

**En pantalla:** cuatro preguntas (¿Cuántos?, ¿Dónde?, ¿Quién?, ¿Cómo respondió la autoridad?) y para qué sirve la respuesta.

**Qué decir:**
> Estas cuatro preguntas son el hilo de la presentación: al final regresamos a cada una con su respuesta. El reto pedía usar el texto como insumo de un modelo, y eso hacemos: leer notas de prensa para contestar estas preguntas.

---

## Parte 2: Cómo lo hicimos (6 minutos 10 segundos)

### Diapositiva 4. De dónde salen los datos (45 segundos)

**En pantalla:** cinco tarjetas: la base de reportajes, siete medios, X, la Plataforma Ciudadana de Fosas y el INEGI.

**Qué decir:**
> La base de reportajes es nuestro trabajo previo: 262 hallazgos verificados a mano. Las notas de los siete medios son las que lee el modelo. X lo agregamos para cubrir estados con poca prensa, pero lo que solo sale en X no entra a las cifras. La Plataforma Ciudadana de Fosas nos sirve para comparar.

### Diapositiva 5. De la nota al hallazgo (1 minuto)

**En pantalla:** el embudo de 2,332 notas a 416 hallazgos nuevos y las cuatro etapas.

**Qué decir:**
> Así se convierte una nota en un dato. De 2,332 notas, 1,967 de verdad hablan de fosas. Con reglas buscamos las que cuentan un hallazgo concreto, y el modelo quita las que no, como columnas de opinión o aniversarios. Al final juntamos las notas que cuentan el mismo hallazgo para no contarlo dos veces y quitamos los que ya estaban en la base. Con los 262 de la base, son 678 hallazgos.

### Diapositiva 6. Qué predecimos (Y) y con qué (X) (45 segundos)

**En pantalla:** una nota inventada y la fila de datos que sale de ella.

**Qué decir:**
> La variable X es siempre el texto. Las variables Y son las preguntas que le hacemos a cada nota: quién encontró el sitio, qué hizo la autoridad, si es un hallazgo concreto, cuántas fosas y cuerpos, dónde y cuándo. Para saber si el modelo acierta, lo comparamos con lo que etiquetamos a mano.

### Diapositiva 7. Los modelos grandes (D y E) leen mejor que los demás (1 minuto)

**En pantalla:** la exactitud balanceada de los diez modelos y tres puntos a la derecha.

**Qué decir:**
> Probamos modelos muy distintos: reglas escritas por nosotros, un modelo de lenguaje que corre en nuestra computadora, una regresión logística entrenada con nuestras etiquetas, los modelos de aprendizaje automático de clase y dos modelos grandes de Anthropic.
>
> Antes de correr D fijamos una regla: solo lo usaríamos si le ganaba al diccionario en quién encontró, en la respuesta de la autoridad y en las negativas. En la respuesta gana con claridad, 63% contra 50%, y esa diferencia difícilmente es suerte (p = 0.012). En quién encontró va adelante, 61% contra 53%, pero con una prueba tan chica todavía puede ser suerte (p = 0.089). En las negativas encontró 12 de 31, contra 8 del diccionario.

### Diapositiva 8. Qué esperábamos de cada modelo (50 segundos)

**En pantalla:** una tabla con lo que lee cada modelo, lo que esperábamos y lo que pasó.

**Qué decir:**
> Antes de ver resultados, cada modelo tenía una apuesta. Del diccionario esperábamos que fallara cuando la nota usa otras palabras, y así fue. El modelo local casi siempre contesta que la autoridad acudió, así que no encuentra lo negativo. La regresión logística parecía ir bien, con 72%, pero vimos que se apoyaba en palabras como "juan" o "miércoles"; al quitarle días, meses y nombres bajó a 56%. Los modelos de clase tampoco mejoraron: con 99 notas para entrenar no alcanza. Los que mejor leen son los que ya vienen entrenados, D y E.

### Diapositiva 9. ¿Sonnet salió mejor que Opus? No exactamente (1 minuto)

**En pantalla:** ocho pruebas con el resultado de D y de E, y por qué nos quedamos con D.

**Qué decir:**
> Opus, el modelo E, es más grande y más caro, así que esperábamos que le ganara a Sonnet. No pasó. En la diapositiva 7, D saca 84 y E 78, pero esa diferencia es una sola nota: en la exactitud balanceada cada "no" vale 5.6 puntos porque solo hay 9. En esa nota la fiscalía encontró el sitio y los colectivos llegaron después a ayudar; E lo contó como hallazgo conjunto.
>
> En las demás pruebas, E gana en cuatro, D en dos y empatan en dos. Con pruebas tan chicas, una o dos notas cambian el ganador, y además la etiqueta es del hallazgo completo, no de lo que dice cada nota. Nos quedamos con D porque la regla pedía que E ganara en las tres pruebas y empató en la respuesta, porque cuesta el doble y porque en casi 4 mil textos los dos contestan casi lo mismo.

### Diapositiva 10. 8 de los 10 estados con más fosas según la prensa también están en nuestro top 10 (50 segundos)

**En pantalla:** los dos rankings de estados, uno junto al otro, y cuatro razones para confiar en los resultados.

**Qué decir:**
> Antes de mostrar resultados, queremos que se vea por qué confiamos en ellos. A la izquierda están los 10 estados con más fosas según la prensa y los 10 con más hallazgos en nuestra muestra: 8 se repiten. Solo en nuestra lista salen Michoacán y la Ciudad de México; solo en la de la prensa, Colima y Chiapas.
>
> La correlación de Spearman mide qué tan parecido es el orden: 1 sería idéntico y 0 nada que ver. Con la base revisada da 0.81 contra la prensa, o sea que los estados con más fosas casi siempre también tienen más hallazgos en nuestra base. Michoacán y Baja California suben porque ahí están La Voz de Michoacán y Zeta Tijuana. Además, la base se revisó dos veces, las fosas cuadran con la prensa y los criterios no mueven mucho el resultado.

---

## Parte 3: Lo que encontramos (4 minutos 50 segundos)

### Diapositiva 11. 678 hallazgos desde 2024, en los 32 estados (1 minuto)

**En pantalla:** el mapa de calor por municipio, el 61% de los cinco estados y los hallazgos por mes.

**Qué decir:**
> Primera y segunda pregunta. 262 hallazgos vienen de la base y 416 de las notas. La línea morada es la tendencia: sube unos 3 hallazgos por mes cada año. Puede ser que haya más fosas, más búsquedas o más notas; con estos datos no podemos separar las tres cosas.
>
> El 61% está en cinco estados: Baja California, Michoacán, Sonora, Sinaloa y Guanajuato. Pero cuatro de ellos son sede de nuestros medios (Zeta Tijuana, La Voz de Michoacán, Proyecto Puente y Revista Espejo), y solo 21 de los 416 hallazgos de las notas salen en dos o más medios. El mapa también mide dónde leemos: un estado sin hallazgos no es un estado sin fosas. Aparte quedan 1,152 pistas que solo aparecieron en X y nadie ha confirmado.

### Diapositiva 12. Las familias encuentran más que la autoridad (1 minuto)

**En pantalla:** quién encontró el sitio, separado por fuente, y el porcentaje de colectivos por estado.

**Qué decir:**
> Tercera pregunta, y la damos separada por fuente. En la base que revisamos a mano, el 65% de los hallazgos los hicieron colectivos de familias, solos o junto con la autoridad, contra 19% de la autoridad por su cuenta. En las notas que leyó el modelo son entre 36% y 46%, porque el modelo deja pasar algunos colectivos. Juntas dan 47%, pero ese total depende de cuántas notas bajemos de cada fuente.
>
> Por estado, entre paréntesis va cuántos hallazgos tiene y qué parte viene del modelo. Ojo con Michoacán: el 88% de sus 98 hallazgos viene del modelo, y ahí la cifra dice más de la mezcla de fuentes que de quién busca. Solo comparamos estados con 10 hallazgos o más.

### Diapositiva 13. Al menos 52 hallazgos en los que la autoridad respondió mal (1 minuto)

**En pantalla:** los tipos de respuesta negativa, la llegada tarde en otro tono de rojo y tres tarjetas.

**Qué decir:**
> Cuarta pregunta. En 52 hallazgos, el 8%, la autoridad respondió mal: lo más común es que minimice o niegue el hallazgo, por ejemplo diciendo que no era una fosa. En otros 13 llegó tarde.
>
> Ese 8% es un piso. En la prueba, el modelo encontró 12 de 31 respuestas negativas, y cuando marca una casi siempre acierta. Si corregimos solo lo que leyó el modelo, porque la base ya la leímos nosotros, la estimación sube a cerca de 13%. Es una estimación, no una cifra exacta: el intervalo va de 8% a 20%. Y que la nota diga que la autoridad acudió no quiere decir que lo hiciera bien; en el 16% la nota no dice nada de la autoridad.

### Diapositiva 14. Tres cifras que miden cosas distintas (50 segundos)

**En pantalla:** 651 de las fiscalías estatales, 32 de la FGR, 433 a 481 de la prensa y 493 a 501 de nuestra muestra.

**Qué decir:**
> Para 2025 hay tres cifras públicas y no miden lo mismo. Las fiscalías estatales reportan 651 fosas, pero solo 16 dieron cifras, y cinco estados juntan tres cuartas partes; Sonora sola tiene 204. La FGR reporta 32, en 6 estados, y en Sonora reporta cero. La prensa, según la Plataforma, registra entre 433 y 481, y es un mínimo, porque cuando la nota no dice cuántas fosas cuenta una. Nosotros, con la misma regla y otros medios, llegamos a 493 a 501. Estas cifras no se pueden sumar, porque una misma fosa puede estar en más de una fuente.

### Diapositiva 15. ¿Por qué las fiscalías cuentan más que la prensa? (1 minuto)

**En pantalla:** la diferencia entre fiscalía y prensa por estado en 2025, por qué una fiscalía puede ver más y las fuentes.

**Qué decir:**
> Porque unos cuantos estados cargan el total: Sonora reporta 136 fosas más que la prensa, y con Chihuahua, Baja California Sur, Jalisco y Sinaloa suma tres cuartas partes de lo que cuentan las fiscalías. En 16 estados pasa lo contrario: la prensa registró fosas y la fiscalía no reportó ninguna. No sabemos en todos por qué; sí sabemos que Veracruz no respondió la solicitud, Morelos dijo que el tema no le correspondía, Baja California reservó sus datos e Hidalgo no da respuestas útiles desde 2023.
>
> Una fiscalía puede ver más porque no todo hallazgo se publica, porque la prensa cuenta una fosa cuando no sabe cuántas y porque cada fiscalía registra con sus criterios. Aun así, en Sonora los colectivos dicen que son más de 204. Un cero de fiscalía no es cero fosas.

---

## Parte 4: Qué concluimos y qué recomendamos (1 minuto 30 segundos)

### Diapositiva 16. Las respuestas a nuestras preguntas (45 segundos)

**En pantalla:** cuatro tarjetas: ¿Cuántos?, ¿Dónde?, ¿Quién? y ¿Cómo respondió la autoridad?

**Qué decir:**
> Regresamos a las cuatro preguntas. Cuántos: 678 hallazgos, y la tendencia sube, aunque no sabemos si son más fosas, más búsquedas o más notas. Dónde: sobre todo en cinco estados, pero cuatro son sede de nuestros medios. Quién: en la base revisada, dos de cada tres los hicieron colectivos de familias. Cómo respondió la autoridad: al menos en el 8% respondió mal, y probablemente más. Además encontramos algo que no preguntamos: las cifras oficiales miden cosas distintas y no se pueden comparar directo.

### Diapositiva 17. Qué sigue (45 segundos)

**En pantalla:** cuatro recomendaciones y los límites del trabajo.

**Qué decir:**
> Cerramos con pistas, no con prioridades, y cada una dice con cuántos hallazgos cuenta: volver a publicar el registro nacional de fosas; preguntar a los colectivos de Ciudad de México, Jalisco y Tamaulipas qué apoyo les falta; usar las diferencias con las fiscalías para pedir información, porque 16 no reportaron fosas en 2025 donde la prensa sí registró; y confirmar las pistas de X, empezando por Puebla.
>
> Y con honestidad sobre los límites: es una muestra de la prensa, el modelo se equivoca, lo negativo casi no sale en las notas y las cifras por estado mezclan dos fuentes. El reporte se actualiza solo cada mes y clasificar las notas nuevas cuesta centavos, así que puede seguir funcionando como monitor. Gracias.

---

## Preguntas que nos pueden hacer

| Pregunta | Respuesta corta |
|---|---|
| ¿Por qué necesitan un modelo y no lo hacen a mano? | Son casi 4,000 notas y posts, y cada mes llegan más. El dato que buscamos (quién encontró, qué hizo la autoridad) viene escrito en el texto, no en una columna. El modelo lo lee siempre con las mismas reglas y lo comparamos contra 123 notas cuya etiqueta sale de la base que revisamos a mano. |
| ¿Qué predice el modelo C? | Una sola cosa: si el hallazgo lo hizo un colectivo, sí o no. Convierte cada nota en el peso de unas 500 palabras (TF-IDF, sin días, meses ni nombres propios) y da una probabilidad. En la prueba saca 0.56 de exactitud balanceada y 0.65 de AUC: ordena mejor que el azar, pero no acierta más que contestar siempre que sí. Lo presentamos como un resultado negativo. Medimos exactitud balanceada porque 8 de cada 10 notas etiquetadas son de colectivos, y un modelo que dice "sí" a todo ya acertaría mucho. |
| Si Opus es más grande, ¿por qué no lo usaron? | La regla que fijamos antes pedía que ganara en quién, respuesta y negativas, y empató en la respuesta. Gana en cuatro de ocho pruebas y pierde en dos, cuesta el doble (6.67 contra 3.13 dólares) y en 3,942 textos contesta lo mismo que Sonnet en el 92% de quién y el 89% de la respuesta. |
| ¿Por qué no sumaron fosas antes? | La regex contaba de más: un sitio que se excava durante semanas sale en muchas notas con la cifra acumulada. Ahora Claude lee la cifra de cada nota y usamos la regla de la Plataforma (menor y mayor cifra; una fosa si no lo dicen). |
| ¿Es representativa la muestra? | No es un censo. Cubre mejor los estados de nuestros siete medios. Por eso siempre decimos "de la muestra" y agregamos X para los estados con menos información. |
| ¿De dónde sale el 13% de respuestas negativas? | Es una estimación. El modelo encuentra 12 de 31 negativas (39%) y acierta en 12 de las 15 que marca (80%). Corregimos con eso solo los hallazgos que leyó el modelo, porque los de la base ya los leímos nosotros, y repetimos la cuenta sorteando hallazgos de la prueba (bootstrap): sale cerca de 13%, con un intervalo de 8% a 20%. |
| ¿Por qué Claude y no el modelo local? | El modelo local casi siempre dice "acudió" y no encuentra las respuestas negativas. Claude gana con claridad en la respuesta de la autoridad (p = 0.012) y va adelante en quién encontró y en las negativas, aunque en quién encontró la diferencia no es significativa con 123 notas (p = 0.089). Además, el modelo local lee solo 250 palabras con instrucciones cortas, así que la comparación no es pareja. La regla para cambiar de modelo la fijamos antes de correrlo. |
| ¿Cuánto costó y qué se le manda a Claude? | Unos 13 dólares en total: clasificar todo con Sonnet, la segunda opinión de Opus, la revisión de pistas, ligas y privacidad, y la propuesta de etiquetas de 100 notas. Se manda el texto de notas y posts, que ya son públicos; solo guardamos categorías, números y fechas, nunca nombres. |
| ¿Cómo bajan los datos de X? | Posts de una lista cerrada de 98 cuentas, con twitterapi.io (un proveedor externo, no la API oficial). Lo que solo viene de X no entra a las cifras hasta que lo confirma un medio. |
| ¿Por qué 12 tópicos? | Probamos 4, 6, 8, 10 y 12 y medimos la perplejidad en notas que el modelo no vio; bajó siempre. También revisamos tres métricas de ldatuning de 4 a 20 tópicos, y piden más tópicos (17 a 20). Nos quedamos con 12 porque se pueden leer y nombrar. Con otras semillas se repiten 7 de los 12, así que los otros 5 se leen con cuidado. |
| ¿Qué cuenta la Plataforma, notas o fosas? | Fosas. Las fiscalías por transparencia, y la prensa con un rango bajo y alto, solo si lo publicaron dos medios o más. Lo verificamos en su nota metodológica. |
| ¿Una fiscalía con cero es una fiscalía que dijo "cero fosas"? | No siempre. En los datos de la Plataforma no se distingue si la fiscalía dijo cero o si no dio la cifra. Sabemos que Veracruz no respondió, Morelos se declaró incompetente y Baja California reservó sus datos. Por eso decimos que "no reportaron fosas". |
| ¿De dónde salen las recomendaciones? | De los mismos datos del reporte: los estados con más respuestas negativas, las fiscalías que no reportaron fosas, los estados donde X tiene más pistas que la muestra y los municipios con más hallazgos. Se recalculan solas cada mes. |
