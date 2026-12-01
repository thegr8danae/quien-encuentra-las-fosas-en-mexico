# Guion de la presentación: ¿Quién encuentra las fosas en México?

Reto de Ciencia de Datos 2 con Global Fund for Women.

Equipo: Danae Jiménez Ramírez (A01660996), Mauricio Sepulveda Soto (A01773731), Salvador Gutiérrez Solorio (A01662403) y Oscar Verdugo Carranza (A01742141).

Duración: unos 14 minutos más preguntas. Son 18 diapositivas en cuatro partes; cada parte la puede presentar una persona del equipo.

El hilo de la presentación: hay una crisis y nadie lleva la cuenta, las familias están llenando ese hueco, por eso usamos texto y un modelo, y al final decimos qué encontramos y qué recomendamos.

Las cifras son de la corrida del 24 de noviembre de 2026, con el modelo D (Claude Sonnet 5.5). Si se vuelve a correr el proyecto antes de presentar, hay que revisarlas contra el reporte (`reporte/reporte.html`) y contra las gráficas de `outputs/figuras/ppt_*.png`, que salen de `scripts/09_figuras_presentacion.R`. Cada vez que digamos un porcentaje hay que recordar que es de una muestra de lo que publicó la prensa, no de todas las fosas del país.

Lo que va abajo de "Qué decir" es lo mismo que trae cada diapositiva en sus notas del orador, con un poco más de detalle. No hay que leerlo palabra por palabra.

---

## Parte 1: Por qué importa (unos 3 minutos)

### Diapositiva 1. Portada

**En pantalla:** el mapa oscuro de México con un punto por municipio, el título y nuestros nombres.

**Qué decir:**
> Cada punto de este mapa es un municipio donde, desde enero de 2024, alguien encontró una fosa clandestina o restos humanos. Son 678 hallazgos en los 32 estados. Y en los que revisamos a mano, dos de cada tres no los encontró el Estado: los encontraron madres, padres y hermanos que buscan a sus familiares.

### Diapositiva 2. La pregunta

**En pantalla:** la pregunta de investigación sobre fondo naranja.

**Qué decir:**
> Nuestra pregunta tiene cuatro partes: cuántos hallazgos de fosas y restos humanos se reportaron desde 2024, dónde se concentran, qué parte hicieron los colectivos de familias buscadoras y cómo respondió la autoridad.

### Diapositiva 3. Hay una crisis y nadie lleva la cuenta

**En pantalla:** tres cifras: 130 mil, 72 mil y 15 de 32.

**Qué decir:**
> Primero, el tamaño del problema. Después de la depuración que presentó el gobierno en marzo de 2026, el registro nacional sigue teniendo unas 130 mil personas desaparecidas o no localizadas. El Comité de la ONU contra la Desaparición Forzada cita cifras oficiales de unos 72 mil cuerpos sin identificar.
>
> Y para las fosas no hay un registro público. La ley obliga a tenerlo, pero el último que publicó la Comisión Nacional de Búsqueda era de agosto de 2023, cubría solo 15 de los 32 estados, y en 2025 se quitó del portal.

### Diapositiva 4. Las cifras oficiales no cuadran

**En pantalla:** 651, 433 a 481 y 32 fosas en 2025.

**Qué decir:**
> Lo que sí hay son cifras sueltas que no coinciden. Para 2025, las fiscalías de los estados dicen 651 fosas, la FGR 32 y la prensa entre 433 y 481. Además, 16 fiscalías dijeron cero mientras la prensa sí encontró fosas en su estado. Veracruz ni siquiera respondió la solicitud, y Morelos dijo que no le correspondía.
>
> Un cero de fiscalía no quiere decir que no haya fosas. Muchas veces quiere decir que no respondió.

---

## Parte 2: Cómo lo hicimos (unos 3 minutos)

### Diapositiva 5. Las familias están llenando ese hueco

**En pantalla:** cuatro tarjetas: 262 hallazgos revisados a mano, 7 medios, 98 cuentas de X y 2 fuentes de comparación.

**Qué decir:**
> Mientras no haya un registro oficial, las familias llenan ese hueco: salen a buscar con palas y varillas, y muchas veces nos enteramos de un hallazgo solo porque las familias lo denuncian y un medio local lo publica. Por eso trabajamos con texto.
>
> Juntamos cuatro cosas:
> - una base de 262 hallazgos que revisamos a mano, leyendo cada reportaje;
> - unas 2,000 notas de siete medios que tienen sus notas abiertas: Zeta Tijuana, La Voz de Michoacán, Proyecto Puente, Revista Espejo, Zona Docs, Pie de Página y A dónde van los desaparecidos;
> - más de 4,600 posts de una lista cerrada de 98 cuentas de X;
> - y para comparar y ubicar, la Plataforma Ciudadana de Fosas y el INEGI.

### Diapositiva 6. ¿Por qué necesitamos un modelo?

**En pantalla:** una nota de ejemplo (inventada) y la tabla con lo que contesta el modelo.

**Qué decir:**
> Las notas no traen una columna que diga quién encontró la fosa o qué hizo la autoridad. Eso viene escrito dentro del texto, y cada medio lo cuenta distinto. Para convertirlo en un dato alguien tiene que leer la nota y decidir.
>
> Con casi 4,000 notas y posts, y más cada mes, hacerlo a mano no es posible. El modelo lee cada nota y contesta siempre las mismas preguntas: si reporta un hallazgo concreto, quién lo encontró, qué hizo la autoridad, cuántas fosas y cuántos cuerpos. En este ejemplo contesta: sí, un colectivo, llegó tarde, 2 fosas, y que la nota no dice cuántos cuerpos.
>
> Después, las notas que cuentan el mismo hallazgo se juntan en una sola fila. Por eso contamos hallazgos y no notas. De esas filas salen el mapa y todos los porcentajes.

### Diapositiva 7. Probamos cuatro modelos

**En pantalla:** la tabla de los modelos A, B, C y D, con D resaltado.

**Qué decir:**
> No sabíamos qué tipo de modelo iba a funcionar mejor, así que probamos cuatro:
> - A, un diccionario de frases que escribimos nosotros;
> - B, un modelo de lenguaje chico que corre en la computadora;
> - C, una regresión logística que entrenamos con nuestras etiquetas;
> - D, Claude Sonnet 5.5, un modelo de lenguaje grande.
>
> Los comparamos contra 123 notas que etiquetamos a mano. Antes de correr D pusimos una regla: solo lo usaríamos si le ganaba al diccionario en quién encontró, en qué hizo la autoridad y en encontrar las respuestas negativas. D gana con claridad en la respuesta de la autoridad: 63% contra 50%, y esa diferencia difícilmente es suerte (p = 0.012). En quién encontró va adelante, 61% contra 53%, pero con 123 notas esa diferencia todavía puede ser suerte (p = 0.089). Y encontró 12 de las 31 respuestas negativas, contra 8 del diccionario. Por eso las cifras usan D.
>
> C solo contesta una pregunta de sí o no, si lo encontró un colectivo. Ahí saca 0.56 de exactitud balanceada y D saca 0.84. C es un resultado negativo: ordena mejor que el azar, pero no acierta más que contestar siempre que sí. Clasificar todo con D costó unos 3 dólares.

---

## Parte 3: Lo que encontramos (unos 5 minutos)

### Diapositiva 8. 678 hallazgos en 32 estados

**En pantalla:** la gráfica de hallazgos por mes con su línea de tendencia.

**Qué decir:**
> En total reunimos 678 hallazgos desde enero de 2024: 262 de la base que revisamos a mano y 416 de las notas de los siete medios. La línea morada es la tendencia: sube unos 3 hallazgos por mes cada año, de 15 al mes en 2024 a 22 en 2025 y 2026. El mes con más hallazgos fue marzo de 2025.
>
> Ojo con leerla: puede ser que haya más fosas, que haya más búsquedas o que se publiquen más notas. Con estos datos no podemos separar las tres cosas.

### Diapositiva 9. El 61% en cinco estados

**En pantalla:** el mapa de calor por municipio.

**Qué decir:**
> Los hallazgos se concentran en cinco estados: Baja California (139), Michoacán (98), Sonora (78), Sinaloa (69) y Guanajuato (30) suman el 61% de la muestra. Por municipio destacan Tijuana, Hermosillo, Ensenada, Culiacán y Reynosa.
>
> Hay que leerlo con mucho cuidado: cuatro de esos cinco estados son sede de uno de nuestros siete medios (Zeta Tijuana, La Voz de Michoacán, Proyecto Puente y Revista Espejo). Además, solo 21 de los 416 hallazgos que salieron de las notas aparecen en dos o más medios. El mapa mide dónde hay fosas, pero también dónde leemos. Que un estado salga vacío no quiere decir que no tenga fosas. En el reporte, cada municipio del mapa tiene una tarjeta con sus datos al darle clic, y abajo hay una tabla con todos los municipios.

### Diapositiva 10. 65% en la base: quién las encuentra

**En pantalla:** las dos cifras por fuente (65% en la base revisada; 36% a 46% en las notas del modelo) y la gráfica de quién encontró los hallazgos, separada por fuente.

**Qué decir:**
> Esta es la respuesta central, y la damos separada por fuente. En la base que revisamos a mano, el 65% de los hallazgos los hicieron colectivos de familias buscadoras, solos o junto con la autoridad, contra 19% de la autoridad por su cuenta. En las notas que leyó el modelo son entre 36% y 46%: el modelo deja pasar algunos colectivos (encuentra 8 de cada 10), así que 36% es un mínimo y 46% es lo que sale si corregimos por lo que se le escapa.
>
> Si juntamos todo da 47%, pero ese número depende de cuántas notas bajemos de cada fuente, así que no lo usamos como cifra principal. Aun con la corrección, el scraper queda abajo de la base: de los 29 puntos de diferencia, unos 10 los explica el modelo y unos 20 que las notas cuentan otros hallazgos, con más casos de la policía y de vecinos.
>
> Buscar es obligación de las fiscalías y de las comisiones de búsqueda, pero en buena parte del país lo están haciendo las familias.

### Diapositiva 11. Dónde cargan las familias con la búsqueda

**En pantalla:** el porcentaje de hallazgos hechos por colectivos en cada estado.

**Qué decir:**
> Por estado cambia mucho, pero hay que ver de dónde viene cada cifra. En Tamaulipas, Baja California Sur, Jalisco, Sonora y Zacatecas, siete de cada diez hallazgos o más los hicieron colectivos. En Michoacán son menos de uno de cada cinco, pero ahí el 88% de sus 98 hallazgos viene del modelo: en su base revisada los colectivos son el 58% y en lo que leyó el modelo, el 12%. Ese 17% dice más de la mezcla de fuentes que de quién busca en Michoacán. Solo comparamos estados con 10 hallazgos o más.

### Diapositiva 12. 8%: qué hace la autoridad

**En pantalla:** la cifra 8% en rojo y la gráfica de la respuesta de la autoridad.

**Qué decir:**
> En tres de cada cuatro hallazgos la nota dice que la autoridad llegó y procesó el sitio. Pero en el 8% respondió mal: no llegó, dijo que no era una fosa o lo minimizó, dejó que el colectivo procesara solo el lugar, o amenazó a las buscadoras. En otro 2% llegó tarde.
>
> Ese 8% hay que leerlo como un mínimo. En el 16% de los casos la nota no dice nada de la autoridad, lo negativo casi nunca cabe en una nota corta, y además el modelo deja pasar negativas: en nuestra prueba encontró 12 de 31, el 39%.

### Diapositiva 13. Contamos fosas con la misma regla que la Plataforma

**En pantalla:** 651 de las fiscalías, 433 a 481 de la prensa según la Plataforma, 493 a 501 de nuestra muestra y 32 de la FGR.

**Qué decir:**
> Una pregunta que nos hicieron fue si la prensa y la fiscalía cuentan fosas o notas. Revisamos la nota metodológica de la Plataforma: las dos cuentan fosas. Nosotros contábamos hallazgos, así que le pedimos al modelo que leyera cuántas fosas dice cada nota, y las contamos con la misma regla que la Plataforma: la menor y la mayor cifra que dan las notas de un hallazgo, y una fosa cuando no dicen cuántas.
>
> En 2025 nos salen entre 493 y 501 fosas, muy cerca de la cifra de prensa de la Plataforma, aunque usamos otros medios. Las fiscalías reportan más en total, pero 16 de ellas dijeron cero en estados donde la prensa sí registró fosas.

### Diapositiva 14. La prensa no cuenta todo igual

**En pantalla:** dos tarjetas: temas de caso y temas de cada medio.

**Qué decir:**
> Además de clasificar, usamos modelado de tópicos (LDA) para ver de qué hablan 1,967 notas sin decirle al modelo qué buscar. Es aprendizaje no supervisado: agrupa palabras que suelen salir juntas. Salieron dos tipos de temas.
>
> Unos son de caso: un solo hecho con tantas notas y palabras tan propias que el modelo le dio su propio tema, como Rancho Izaguirre o Ayotzinapa. Los otros reflejan la forma de escribir de cada medio: nota roja en Michoacán y Baja California, hallazgos en campo en Sonora y Chihuahua, y memoria en Zona Docs, de Jalisco.
>
> Eso nos confirma que la muestra no es neutral: lo que sabemos de cada estado depende mucho de qué medio lo cubre.

### Diapositiva 15. X nos dio pistas donde casi no hay prensa

**En pantalla:** 1,152 posibles hallazgos, 238 pistas sólidas y 72 hallazgos que también salieron en X.

**Qué decir:**
> Como siete medios no cubren todo el país, también leímos posts de 98 cuentas de X: medios, comisiones de búsqueda y organizaciones, nunca cuentas de familias. Salieron 1,152 posibles hallazgos que solo aparecieron en X. No los sumamos a las cifras porque ningún medio los ha confirmado, pero Claude los revisó y marcó 238 como pistas sólidas.
>
> Lo interesante es dónde están: en Puebla, Jalisco, Veracruz, Tabasco, el Estado de México y Colima hay más pistas sólidas en X que hallazgos en toda nuestra muestra.

---

## Parte 4: Qué concluimos y qué recomendamos (unos 3 minutos)

### Diapositiva 16. Lo que encontramos

**En pantalla:** cuatro tarjetas: ¿Cuántos?, ¿Dónde?, ¿Quién? y ¿Cómo respondió la autoridad?

**Qué decir:**
> Regresamos a la pregunta.
> - ¿Cuántos? 678 hallazgos desde 2024 y, en 2025, entre 493 y 501 fosas. La tendencia sube, aunque puede ser más fosas, más búsquedas o más notas.
> - ¿Dónde? Sobre todo en el noroeste, Michoacán y Guanajuato, pero cuatro de esos cinco estados son sede de nuestros medios; X empieza a mostrar huecos.
> - ¿Quién? En la base revisada, los colectivos de familias hicieron el 65%; en las notas que leyó el modelo, entre 36% y 46%. En las dos fuentes hacen más que la autoridad sola.
> - ¿Cómo respondió la autoridad? Casi siempre la nota dice que llegó, pero al menos en el 8% no lo hizo, lo minimizó o amenazó a las buscadoras.
>
> Y lo más importante: sin un registro oficial, el texto de la prensa sí se puede convertir en datos.

### Diapositiva 17. Para qué sirven estos datos

**En pantalla:** cuatro tarjetas de recomendaciones.

**Qué decir:**
> Estos datos no sirven solo para describir el problema. Son pistas para revisar, no una lista de prioridades, y cada una dice con cuántos hallazgos cuenta.
> - A quienes apoyan a los colectivos, como Global Fund for Women: en Ciudad de México (19 hallazgos, 26% con respuesta negativa), Jalisco (27, 22%) y Tamaulipas (29, 17%) la autoridad respondió mal más seguido. Vale la pena preguntar a los colectivos de esos estados si les hace falta apoyo legal, seguridad o equipo.
> - A los colectivos y organizaciones les dan evidencia para pedir información por transparencia: 16 fiscalías dijeron cero fosas en 2025 donde la prensa sí registró, como Baja California (23 según la prensa) y Guanajuato (20).
> - A los medios les señalan estados donde X tiene más pistas que nuestra muestra, como Puebla (39 pistas contra 5 hallazgos) y Veracruz (26 contra 14); primero hay que confirmarlas.
> - A las autoridades: hace falta volver a publicar el registro nacional de fosas. Los municipios con más hallazgos, como Tijuana (55), Hermosillo (37) y Ensenada (30), son un punto de partida para revisar la capacidad forense.
>
> Como el reporte se actualiza solo cada mes y clasificar las notas nuevas cuesta centavos, puede funcionar como un monitor permanente.

### Diapositiva 18. Gracias

**En pantalla:** la nota de ética y nuestros nombres.

**Qué decir:**
> Antes de cerrar, una aclaración de ética. No guardamos ni mostramos nombres de víctimas, fichas de búsqueda ni ubicaciones exactas; cada punto del mapa está en el centro de su municipio. Antes de publicar una liga revisamos que no trajera el nombre de una víctima: 59 se quedaron fuera. Y en los posts de X, una segunda revisión tapó 108 nombres que la primera limpieza había dejado. De X solo leímos cuentas de medios, instituciones y organizaciones.
>
> Todo lo que mostramos es una muestra de lo que publicó la prensa, no un censo. Gracias.

---

## Preguntas que nos pueden hacer

| Pregunta | Respuesta corta |
|---|---|
| ¿Por qué necesitan un modelo y no lo hacen a mano? | Son casi 4,000 notas y posts, y cada mes llegan más. El dato que buscamos (quién encontró, qué hizo la autoridad) viene escrito en el texto, no en una columna. El modelo lo lee siempre con las mismas reglas y lo comparamos contra 123 notas que sí etiquetamos a mano. |
| ¿Qué predice el modelo C? | Una sola cosa: si el hallazgo lo hizo un colectivo, sí o no. Convierte cada nota en el peso de unas 500 palabras (TF-IDF, sin días, meses ni nombres propios) y da una probabilidad. En la prueba saca 0.56 de exactitud balanceada y 0.65 de AUC: ordena mejor que el azar, pero no acierta más que contestar siempre que sí. Lo presentamos como un resultado negativo. Medimos exactitud balanceada porque 8 de cada 10 notas etiquetadas son de colectivos, y un modelo que dice "sí" a todo ya acertaría mucho. |
| ¿Por qué no sumaron fosas antes? | La regex contaba de más: un sitio que se excava durante semanas sale en muchas notas con la cifra acumulada. Ahora Claude lee la cifra de cada nota y usamos la regla de la Plataforma (menor y mayor cifra; una fosa si no lo dicen). |
| ¿Es representativa la muestra? | No es un censo. Cubre mejor los estados de nuestros siete medios. Por eso siempre decimos "de la muestra" y agregamos X para los estados con menos información. |
| ¿Por qué Claude y no el modelo local? | El modelo local casi siempre dice "acudió" y no encuentra las respuestas negativas. Claude gana con claridad en la respuesta de la autoridad (p = 0.012) y va adelante en quién encontró y en las negativas, aunque en quién encontró la diferencia no es significativa con 123 notas (p = 0.089). Además, el modelo local lee solo 250 palabras con instrucciones cortas, así que la comparación no es pareja. La regla para cambiar de modelo la fijamos antes de correrlo. |
| ¿Cuánto costó y qué se le manda a Claude? | Unos 5 dólares en total: clasificación, revisión de pistas, ligas y privacidad. Se manda el texto de notas y posts, que ya son públicos; solo guardamos categorías, números y fechas, nunca nombres. |
| ¿Cómo bajan los datos de X? | Posts de una lista cerrada de 98 cuentas, con twitterapi.io (un proveedor externo, no la API oficial). Lo que solo viene de X no entra a las cifras hasta que lo confirma un medio. |
| ¿Por qué 12 tópicos? | Probamos 4, 6, 8, 10 y 12 y medimos la perplejidad en notas que el modelo no vio; bajó siempre. También revisamos tres métricas de ldatuning de 4 a 20 tópicos, y piden más tópicos (17 a 20). Nos quedamos con 12 porque se pueden leer y nombrar. Con otras semillas se repiten 7 de los 12, así que los otros 5 se leen con cuidado. |
| ¿Qué cuenta la Plataforma, notas o fosas? | Fosas. Las fiscalías por transparencia, y la prensa con un rango bajo y alto, solo si lo publicaron dos medios o más. Lo verificamos en su nota metodológica. |
| ¿De dónde salen las recomendaciones? | De los mismos datos del reporte: los estados con más respuestas negativas, las fiscalías que dijeron cero, los estados donde X tiene más pistas que la muestra y los municipios con más hallazgos. Se recalculan solas cada mes. |
