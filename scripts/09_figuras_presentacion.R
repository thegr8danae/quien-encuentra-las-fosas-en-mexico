# 09_figuras_presentacion.R
# Hace las dos imágenes fijas (PNG) de la presentación final: la portada y el
# mapa de calor. Las demás gráficas de la presentación se hacen en PowerPoint.
# No cambia ningún dato: solo lee data/final y data/raw.
#
# Entrada: data/final/hallazgos_mapa.csv (06),
#          data/raw/inegi/estados_inegi.geojson y municipios_inegi.geojson (01c)
# Salida:  outputs/figuras/ppt_portada.png y ppt_mapa_calor.png (1600 x 900 px)
#
# Se corre a mano cuando se quiera rehacer la presentación con datos nuevos.
#
# Estado: LISTO.

library(tidyverse)
library(sf)
library(classInt)
library(here)

# ---- Parámetros ----
dir_salida <- here("outputs", "figuras")
ancho <- 10; alto <- 5.625; dpi <- 160          # 1600 x 900 px
fondo_claro  <- "#f6f3ee"
fondo_oscuro <- "#1a0f27"

# Recibe una gráfica y un nombre; la guarda como PNG en outputs/figuras.
guardar <- function(grafica, nombre, fondo = fondo_claro) {
  ggsave(file.path(dir_salida, paste0("ppt_", nombre, ".png")), grafica,
         width = ancho, height = alto, dpi = dpi, bg = fondo)
}

# ---- Datos ----
todos <- read_csv(here("data", "final", "hallazgos_mapa.csv"),
                  col_types = cols(cve_ent = col_character(), cve_mun = col_character()))
muestra <- todos %>% filter(fuente != "x")
estados_geo <- read_sf(here("data", "raw", "inegi", "estados_inegi.geojson"))
municipios_geo <- read_sf(here("data", "raw", "inegi", "municipios_inegi.geojson"))

# ---- 1. Portada: un punto por municipio con hallazgos ----
puntos <- muestra %>% filter(!is.na(lon)) %>% count(lon, lat, name = "n")
portada <- ggplot() +
  geom_sf(data = estados_geo, fill = "#2b1d3d", color = "#4f3f66", linewidth = 0.3) +
  geom_point(data = puntos, aes(x = lon, y = lat, size = 3 + 2.2 * sqrt(n)), color = "#eb6834", alpha = 0.22) +
  geom_point(data = puntos, aes(x = lon, y = lat, size = 0.8 + 0.7 * sqrt(n)), color = "#ffc29b", alpha = 0.95) +
  scale_size_identity() +
  # México queda a la derecha para dejarle espacio al título de la portada.
  coord_sf(xlim = c(-142, -86.4), ylim = c(13.6, 33.4), expand = FALSE) +
  theme_void() +
  theme(plot.background = element_rect(fill = fondo_oscuro, color = NA))
guardar(portada, "portada", fondo_oscuro)

# ---- 2. Mapa de calor por municipio ----
por_mun <- muestra %>% filter(!is.na(cve_mun)) %>% count(cve_mun, name = "hallazgos")
calor <- municipios_geo %>% inner_join(por_mun, by = "cve_mun")
cortes <- unique(classIntervals(calor$hallazgos, n = 5, style = "jenks")$brks)
calor <- calor %>% mutate(rango = cut(hallazgos, breaks = cortes, include.lowest = TRUE, dig.lab = 3))
g_mapa <- ggplot() +
  geom_sf(data = estados_geo, fill = "#fbf8f3", color = "#b9b2a6", linewidth = 0.3) +
  geom_sf(data = calor, aes(fill = rango), color = NA) +
  scale_fill_brewer(palette = "YlOrRd", name = "Hallazgos\npor municipio") +
  coord_sf(xlim = c(-118.8, -86.3), ylim = c(14.2, 33.3), expand = FALSE) +
  theme_void(base_size = 20) +
  theme(plot.background = element_rect(fill = fondo_claro, color = NA),
        legend.position = c(0.14, 0.25))
guardar(g_mapa, "mapa_calor")

# ---- Revisión ----
archivos <- list.files(dir_salida, pattern = "^ppt_.*\\.png$", full.names = TRUE)
message("Figuras guardadas: ", length(archivos))
print(tibble(archivo = basename(archivos), kb = round(file.size(archivos) / 1024)))
message("Hallazgos de la muestra usados: ", nrow(muestra), " (es una muestra, no un censo)")
