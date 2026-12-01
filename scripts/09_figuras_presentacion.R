# 09_figuras_presentacion.R
# Hace las imágenes fijas (PNG) de la presentación final, con los mismos datos
# y colores del reporte. No cambia ningún dato: solo lee data/final y data/raw.
#
# Entrada: data/final/hallazgos_mapa.csv y panel_mes_entidad.csv (06),
#          data/raw/inegi/estados_inegi.geojson y municipios_inegi.geojson (01c)
# Salida:  outputs/figuras/ppt_*.png (1600 × 900 px)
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
ancho <- 10; alto <- 5.625; dpi <- 160          # 1600 × 900 px
fondo_claro  <- "#f6f3ee"
fondo_oscuro <- "#1a0f27"
texto_oscuro <- "#22202b"
negativas <- c("no_acudio", "minimizo_nego", "colectivo_proceso_solo", "amenazas_criminalizacion")

# Estilo común de las gráficas claras
theme_set(theme_minimal(base_size = 20) +
            theme(plot.background = element_rect(fill = fondo_claro, color = NA),
                  panel.grid.minor = element_blank(),
                  panel.grid.major.y = element_blank(),
                  panel.grid.major.x = element_line(color = "#e3ddd3"),
                  axis.text = element_text(color = "#4a4652"),
                  plot.margin = margin(20, 30, 20, 20)))

# Recibe una gráfica y un nombre; la guarda como PNG en outputs/figuras.
guardar <- function(grafica, nombre, fondo = fondo_claro) {
  ggsave(file.path(dir_salida, paste0("ppt_", nombre, ".png")), grafica,
         width = ancho, height = alto, dpi = dpi, bg = fondo)
}

# ---- Datos ----
todos <- read_csv(here("data", "final", "hallazgos_mapa.csv"),
                  col_types = cols(cve_ent = col_character(), cve_mun = col_character()))
muestra <- todos %>% filter(fuente != "x")
panel <- read_csv(here("data", "final", "panel_mes_entidad.csv"), col_types = cols(cve_ent = col_character()))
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

# ---- 2. Cuándo: hallazgos por mes con su tendencia ----
por_mes <- panel %>%
  group_by(anio, mes) %>%
  summarise(hallazgos = sum(hallazgos), .groups = "drop") %>%
  mutate(fecha = as.Date(sprintf("%d-%02d-01", anio, mes))) %>%
  filter(fecha < as.Date(format(Sys.Date(), "%Y-%m-01")))
tendencia <- ggplot(por_mes, aes(x = fecha, y = hallazgos)) +
  geom_area(fill = "#2a78d6", alpha = 0.12) +
  geom_line(color = "#2a78d6", linewidth = 1.2) +
  geom_point(color = "#2a78d6", size = 2.2) +
  geom_smooth(method = "lm", se = FALSE, color = "#5b1f4f", linewidth = 1.4, formula = y ~ x) +
  scale_x_date(date_labels = "%b %Y", date_breaks = "6 months") +
  labs(x = NULL, y = "Hallazgos por mes") +
  theme(panel.grid.major.y = element_line(color = "#e3ddd3"), panel.grid.major.x = element_blank())
guardar(tendencia, "tendencia")

# ---- 3. Quién: de mayor a menor ----
grupo <- function(x) case_when(x %in% c("colectivo", "conjunto") ~ "Colectivo de familias",
                               x == "autoridad" ~ "Autoridad",
                               x == "ciudadano_denuncia" ~ "Ciudadano o denuncia",
                               TRUE ~ "La nota no lo dice")
colores_quien <- c("Colectivo de familias" = "#eb6834", "Ciudadano o denuncia" = "#1baf7a",
                   "Autoridad" = "#6250d6", "La nota no lo dice" = "#9a9893")
quien <- muestra %>% count(g = grupo(quien_encontro)) %>% mutate(pct = round(100 * n / sum(n)))
g_quien <- ggplot(quien, aes(x = pct, y = reorder(g, pct), fill = g)) +
  geom_col(width = 0.65) +
  geom_text(aes(label = paste0(pct, "%")), hjust = -0.2, size = 9, fontface = "bold", color = texto_oscuro) +
  scale_fill_manual(values = colores_quien, guide = "none") +
  scale_x_continuous(limits = c(0, 60), expand = c(0, 0)) +
  labs(x = "% de los hallazgos de la muestra", y = NULL) +
  theme(axis.text.y = element_text(size = 22, color = texto_oscuro))
guardar(g_quien, "quien")

# ---- 4. % por colectivos en cada estado (10 hallazgos o más) ----
por_estado <- muestra %>%
  group_by(estado) %>%
  summarise(n = n(), pct = round(100 * mean(quien_encontro %in% c("colectivo", "conjunto")))) %>%
  filter(n >= 10) %>%
  mutate(estado = str_remove(estado, " de (Ocampo|Ignacio de la Llave|Zaragoza)$"))
g_estado <- ggplot(por_estado, aes(x = pct, y = reorder(estado, pct))) +
  geom_col(fill = "#eb6834", width = 0.7) +
  geom_text(aes(label = paste0(pct, "%")), hjust = -0.2, size = 5.6, color = texto_oscuro) +
  scale_x_continuous(limits = c(0, 105), expand = c(0, 0)) +
  labs(x = "% de los hallazgos del estado que hicieron colectivos", y = NULL)
guardar(g_estado, "colectivos_estado")

# ---- 5. Qué hace la autoridad, con las negativas resaltadas ----
nombres_resp <- c(minimizo_nego = "Minimizó o negó", no_acudio = "No acudió",
                  colectivo_proceso_solo = "El colectivo procesó solo",
                  amenazas_criminalizacion = "Amenazas", acudio_con_retraso = "Llegó tarde",
                  acudio_proceso = "Acudió y procesó", no_especificado = "La nota no lo dice")
resp <- muestra %>%
  count(respuesta_autoridad) %>%
  mutate(pct = 100 * n / sum(n),
         tipo = case_when(respuesta_autoridad %in% negativas ~ "negativa",
                          respuesta_autoridad == "acudio_con_retraso" ~ "tardia",
                          respuesta_autoridad == "no_especificado" ~ "no_dice",
                          TRUE ~ "acudio"),
         etiqueta = if_else(pct < 1, "<1%", paste0(round(pct), "%")),
         nombre = factor(nombres_resp[respuesta_autoridad], levels = rev(nombres_resp)))
g_resp <- ggplot(resp, aes(x = pct, y = nombre, fill = tipo)) +
  geom_col(width = 0.65) +
  geom_text(aes(label = etiqueta), hjust = -0.2, size = 7.5, color = texto_oscuro) +
  scale_fill_manual(values = c(negativa = "#b8262a", tardia = "#f2a093", acudio = "#7b8fa8",
                               no_dice = "#e0ddd6"), guide = "none") +
  scale_x_continuous(limits = c(0, 90), expand = c(0, 0)) +
  labs(x = "% de los hallazgos de la muestra", y = NULL) +
  theme(axis.text.y = element_text(size = 21, color = texto_oscuro))
guardar(g_resp, "autoridad")

# ---- 6. Mapa de calor por municipio ----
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
