# Cambios de la presentación, versión 2

Archivo nuevo: `Presentación - Quién encuentra las fosas en México v2.pptx`, en la carpeta de arriba del proyecto, junto a la versión anterior, que no se tocó. Pasa de 14 a 17 diapositivas. Las cifras son de la corrida del 1 de diciembre de 2026.

Reglas que seguimos en toda la versión:

- Mismo diseño: fondo crema, títulos en Cambria, los mismos colores, íconos en círculos de color y el pie con el título y el número de página. El pie sigue en 10 puntos, igual que antes; todo lo demás está en 14 puntos o más.
- El rojo quedó solo para lo negativo. Cambiaron de color el "72 mil" de la diapositiva 2, el 61% de la 11, la frase "Un cero de fiscalía no es cero fosas" y el ícono de la autoridad en las diapositivas 3 y 16.
- Las gráficas son nativas de PowerPoint y se pueden editar. Las tablas nuevas usan el estilo de la tabla de la diapositiva 6.
- Cada diapositiva nueva o cambiada tiene notas del orador.
- Ya están aplicados los cambios de `cambios_presentacion.md` (retro del 1 de diciembre).

## Cambios por diapositiva

| v2 | Antes | Qué cambió |
|---|---|---|
| 1 a 4 | 1 a 4 | Solo tamaños de letra (mínimo 14) y colores (sin rojo). |
| 5 | 5 | El título de la gráfica ahora sale de los datos: "De 2,332 notas a 416 hallazgos nuevos" (antes decía 418). Total: 678. |
| 6 | 6 | Solo tamaño de letra. |
| 7 | 7 | Título nuevo: "Los modelos grandes (D y E) leen mejor que los demás". Se quitó "Ganó en las tres": D gana con claridad en la respuesta (63% contra 50%, p = 0.012) y en quién va adelante (61% contra 53%), pero sin significancia (p = 0.089). Gráfica con los valores nuevos (C bajó a 56%). |
| 8 | (nueva) | "Qué esperábamos de cada modelo": tabla Modelo / Qué lee / Qué esperábamos / Qué pasó. |
| 9 | (nueva) | "¿Sonnet salió mejor que Opus? No exactamente": D contra E en ocho pruebas, la nota en la que difieren y por qué nos quedamos con D. |
| 10 | 8 | Se cambió la gráfica de dispersión por dos rankings de los 10 estados con más fosas (prensa) y más hallazgos (muestra). Título: "8 de los 10 estados con más fosas según la prensa también están en nuestro top 10". Se explica Spearman en palabras y el efecto de La Voz de Michoacán y Zeta Tijuana. Se quedan los puntos de etiquetas revisadas, fosas y criterios. |
| 11 | 9 | 678 hallazgos, Tijuana (55) y la frase sobre la sede de los medios (21 de 416 en dos o más medios). |
| 12 | 10 | Título "Las familias encuentran más que la autoridad". Gráfica con dos series (base y modelo), estados con hallazgos y % del modelo, y la nota de Michoacán. |
| 13 | 11 | Rediseño completo: "Al menos 52 hallazgos en los que la autoridad respondió mal". Gráfica de conteos con la llegada tarde en otro tono de rojo y tres tarjetas: "Es un piso", "Llegar no es responder bien" y "Donde más pasa". |
| 14 | 12 | "Tres cifras que miden cosas distintas": cuatro tarjetas (651, 32, 433 a 481 y 493 a 501), cada una con quién cuenta y qué cuenta, y "No se pueden sumar". Se quitó la frase equivocada de que 16 fiscalías "dijeron" cero. |
| 15 | (nueva) | "¿Por qué las fiscalías cuentan más que la prensa?": gráfica divergente de fiscalía menos prensa en 2025, razones y fuentes en APA. |
| 16 | 13 | Textos de `cambios_presentacion.md`; en la autoridad se agrega que la estimación llega a cerca de 13%. |
| 17 | 14 | Recomendaciones de `cambios_presentacion.md`, con "16 fiscalías no reportaron fosas" en lugar de "dijeron cero". Se agregó el límite de las cifras por estado y se actualizó el de las 100 notas (ya tienen propuesta del modelo E, falta revisarla). |

## Corrección en el reporte

La única cifra o hecho que cambió en `reporte.qmd` es la frase de las recomendaciones: decía que las fiscalías "dijeron no haber encontrado fosas" y ahora dice que "no reportaron fosas" (también el comentario del código que arma `fisc_cero`). En los datos de la Plataforma un cero no distingue entre una fiscalía que dijo cero y una que no dio la cifra. Corregimos la misma frase en `explicacion_general.md`, en `cambios_presentacion.md` y en el guion.

## De dónde sale cada cifra nueva

| Diapositiva | Cifra | Archivo |
|---|---|---|
| 7 | p = 0.012 y p = 0.089 | `outputs/validacion_d_vs_a.csv` |
| 7, 8 | Exactitud balanceada de los diez modelos | `outputs/validacion_modelo_c.csv` (Notas de medios, 41 notas) |
| 8 | A encuentra 8 de 31 negativas; D, 12 | `outputs/validacion_negativas.csv` (mismo_hallazgo) |
| 8 | B contesta "acudió y procesó" en 100 de 123 notas | `data/processed/prueba_modelo.csv` |
| 8 | C sacaba 72% antes de quitar días, meses y nombres | `outputs/cambios_retro.md` y `explicacion_general.md` |
| 8, 9 | Costo de D (3.13) y de E (6.67) | `data/processed/bitacora_claude.csv` (piloto, prueba y todo) |
| 9 | Quién y respuesta, D contra E | `outputs/validacion_modelo.csv` (nota_completa y mismo_hallazgo) |
| 9 | Negativas, fosas y fecha | `outputs/validacion_negativas.csv` y `outputs/validacion_cifras.csv` |
| 9 | Posts de X, 78 contra 77 | `outputs/validacion_modelo_c.csv` (Posts de X) |
| 9 | 32 «sí» y 9 «no»; 25 de 32; 8 y 7 de 9; la nota en la que difieren | `data/processed/prueba_modelo_c.csv` con `notas_claude.csv` y `notas_opus.csv` |
| 9 | Coinciden en 92% de quién y 89% de la respuesta en 3,942 textos | `data/processed/notas_claude.csv` y `notas_opus.csv` |
| 10 | Rankings de estados | `outputs/validacion_estados.csv` |
| 10 | Spearman 0.81 y 0.68 | Los del reporte (`reporte.qmd`, sección de validación), calculados con la base |
| 10 | 43 de 50 bien en la segunda revisión | `data/raw/reportajes/hallazgos_reportajes_2024_2026.csv` (`revision_independiente`) |
| 10 | 4% a 6% con ventanas de 2 y 5 días | `outputs/criterios_revision.csv` |
| 11 | 21 de 416 en dos o más medios | `data/final/hallazgos_mapa.csv` (`n_medios`) |
| 12 | Quién por fuente; estados con % del modelo | `data/final/hallazgos_mapa.csv` |
| 12 | 46% corregido | `outputs/correccion_colectivos.csv` |
| 13 | 52 negativas (36, 8, 7 y 1), 13 tarde, 74% y 16% | `data/final/hallazgos_mapa.csv` |
| 13 | 12 de 31 y 12 de 15 | `outputs/validacion_negativas.csv` |
| 13 | Estimación cerca de 13% (8% a 20%) | Cálculo nuevo con `prueba_modelo.csv`, `notas_claude.csv` y `hallazgos_mapa.csv`; se explica abajo |
| 13 | Ciudad de México 5 de 19, Jalisco 6 de 27, Tamaulipas 5 de 29 | `data/final/hallazgos_mapa.csv` |
| 14, 15 | 651, 32, 433 a 481 y diferencias por estado | `data/processed/pcdf_estatal_2024_2025.csv` (que sale de `data/raw/pcdf/`) |
| 15 | Baja California reservó sus datos; los colectivos de Sonora dicen que son más de 204 | Grupo Animal (Esquerra, 2026) |
| 15 | Veracruz no respondió; Morelos se declaró incompetente | `pcdf_estatal_2024_2025.csv` (`respuesta_fiscalia_documentada`) |

**Cómo sale la estimación de 13%.** El modelo D encuentra 12 de las 31 respuestas negativas de la prueba (sensibilidad de 39%) y acierta en 12 de las 15 que marca (precisión de 80%). La fórmula es observado × precisión ÷ sensibilidad. Solo la aplicamos a los 416 hallazgos que leyó el modelo, porque los 262 de la base los etiquetamos nosotros. El intervalo sale de 2,000 repeticiones de un bootstrap que sortea los 56 hallazgos de la prueba, no las notas.

## Cifras que pidieron y que salieron distintas en los datos

| Lo que se pidió | Lo que dicen los datos | Qué hicimos |
|---|---|---|
| 680 hallazgos | 678 (después de los cambios en duplicados) | Usamos 678. Las negativas siguen siendo 52 (8%). |
| C: 72% | 56%. El 72% era antes de quitar días, meses y nombres propios del vocabulario | La tabla dice 56% y menciona el 72% de antes. |
| Modelos de clase: 47% a 61% | 45% a 61% | Usamos 45% a 61%. |
| E: "igual o mejor en casi todo" | E gana 4 de 8 pruebas, D gana 2 (colectivo y fecha) y empatan 2 | La tabla dice "gana 4 de 8 pruebas, pierde 2 y cuesta el doble". |
| Estimación de negativas de cerca de 16% | 15.9% si se corrige toda la muestra; 12.9% si solo se corrige lo que leyó el modelo | Usamos "entre 8% y cerca de 13%", porque la base no la clasificó el modelo. |
| Tarjeta "Cuando se lee el reportaje completo, aparece más" | En la base, 19 de 262 hallazgos (7.3%) tienen respuesta negativa, menos que el 8% general | No va. |
| Spearman de 0.81 y 0.68 | Son los del reporte, calculados con la base. Con toda la muestra salen 0.79 y 0.67 | En la diapositiva decimos que son de la base revisada; las notas del orador mencionan el 0.79. |
| Referencias "Grupo Animal (2026)" y "Publimetro (2026)" | Las dos notas tienen autor: Frasua Esquerra y Alejandro Granados, las dos del 21 de octubre de 2026 | En APA van con autor. |

## Lo que no pudimos verificar (y no está en las diapositivas)

- Que la FGR solo cuente las fosas de sus propios casos federales. Ninguna de las dos notas lo dice así; Publimetro habla de criterios de registro distintos y de falta de información homologada.
- Que la Ciudad de México registre "sitios de hallazgo" y no fosas. No aparece en las notas que leímos ni en los datos de la Plataforma.
- Las "11 fiscalías que no dieron información útil" de Publimetro: con las 16 que sí dieron cifras suman 27, no 32, y la nota no dice cuáles son.
- Cuáles de las 16 fiscalías sin fosas en 2025 dijeron cero y cuáles no dieron cifra. Los datos no lo distinguen. Solo sabemos de Veracruz y Morelos (datos de la Plataforma), y de Baja California, Hidalgo, Nayarit y Quintana Roo (Grupo Animal). Por eso dice "no reportaron fosas".
- No leímos la nota metodológica de la Plataforma en esta revisión; lo que dice el guion sobre ella viene de cuando la revisamos antes.

## Tiempos

Con 17 diapositivas el guion suma 14 minutos y 20 segundos. Cabe en los 15 minutos, pero con muy poco margen; el guion dice qué diapositivas se pueden acortar.
