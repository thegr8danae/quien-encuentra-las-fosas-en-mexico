# 01a_descarga_pcdf.R
# Baja la base de la Plataforma Ciudadana de Fosas (Data Cívica, Artículo 19
# y PDH Ibero) y deja una tabla larga desde 2024: una fila por fuente, año y
# municipio. Las fuentes son prensa, fiscalías estatales y FGR.
# Se usa después en 06_brecha.R.
#
# Salida: data/processed/pcdf_desde_2024.csv

library(readr)
library(dplyr)
library(here)

url_pcdf    <- "https://plataformaciudadanadefosas.org/assets/bases_pcdf-2025.zip"
dir_pcdf    <- here("data", "raw", "pcdf")
zip_pcdf    <- file.path(dir_pcdf, "bases_pcdf-2025.zip")
anio_inicio <- 2024

# Cuando la Plataforma publique la actualización de 2026, el nombre del zip y
# de los CSV va a cambiar (upd-2026). Hay que ajustar url_pcdf y "archivos".
archivos <- c(
  prensa  = "hallazgos_prensa__upd-2025.csv",
  estatal = "hallazgos_statefis__upd-2025.csv",
  fgr     = "hallazgos_fgr__upd-2025.csv"
)

dir.create(dir_pcdf, recursive = TRUE, showWarnings = FALSE)

# 1. Descargar (solo si no está ya) y descomprimir sin la carpeta __MACOSX
if (!file.exists(zip_pcdf)) {
  download.file(url_pcdf, zip_pcdf, mode = "wb")
}
unzip(zip_pcdf, files = archivos, exdir = dir_pcdf)

leer <- function(archivo) {
  read_csv(file.path(dir_pcdf, archivo), show_col_types = FALSE)
}

# 2. Homologar columnas.
# La prensa trae un rango (bajo y alto) porque cada medio reporta cifras
# distintas. En las fiscalías el bajo y el alto son el mismo número.
prensa <- leer(archivos["prensa"]) %>%
  transmute(fuente = "prensa", year, id_ent, nom_ent, id_mun, nom_mun,
            fosas_bajo, fosas_alto,
            cuerpos_bajo, cuerpos_alto,
            restos_bajo, restos_alto)

estatal <- leer(archivos["estatal"]) %>%
  transmute(fuente = "fiscalia_estatal", year, id_ent, nom_ent, id_mun, nom_mun,
            fosas_bajo   = total_fosas,   fosas_alto   = total_fosas,
            cuerpos_bajo = total_cuerpos, cuerpos_alto = total_cuerpos,
            restos_bajo  = total_restos_fragmentos,
            restos_alto  = total_restos_fragmentos)

fgr <- leer(archivos["fgr"]) %>%
  transmute(fuente = "fgr", year, id_ent, nom_ent, id_mun, nom_mun,
            fosas_bajo   = total_fosas,   fosas_alto   = total_fosas,
            cuerpos_bajo = total_cuerpos, cuerpos_alto = total_cuerpos,
            restos_bajo  = total_restos_fragmentos,
            restos_alto  = total_restos_fragmentos)

# 3. Desde 2024, solo filas con algún hallazgo, y claves INEGI como texto.
# id_mun = 0 son hallazgos sin municipio identificado.
# OJO: que una fiscalía no aparezca no significa cero fosas. Veracruz no
# respondió la solicitud y Morelos se declaró incompetente (ver metodología).
pcdf <- bind_rows(prensa, estatal, fgr) %>%
  filter(year >= anio_inicio) %>%
  filter(fosas_alto > 0 | cuerpos_alto > 0 | restos_alto > 0) %>%
  mutate(
    cve_ent = sprintf("%02d", id_ent),
    cve_mun = if_else(id_mun == 0, NA_character_,
                      paste0(cve_ent, sprintf("%03d", id_mun))),
    nom_mun = if_else(id_mun == 0, "Sin municipio", nom_mun)
  ) %>%
  select(fuente, year, cve_ent, nom_ent, cve_mun, nom_mun,
         fosas_bajo, fosas_alto, cuerpos_bajo, cuerpos_alto,
         restos_bajo, restos_alto) %>%
  arrange(fuente, year, cve_ent, cve_mun)

# 4. Revisión rápida. Tienen que salir estas fosas:
#    2024: fiscalías 786, FGR 18, prensa 585 a 618
#    2025: fiscalías 651, FGR 32, prensa 433 a 481
pcdf %>%
  group_by(fuente, year) %>%
  summarise(fosas_bajo   = sum(fosas_bajo),
            fosas_alto   = sum(fosas_alto),
            cuerpos_bajo = sum(cuerpos_bajo),
            cuerpos_alto = sum(cuerpos_alto),
            .groups = "drop") %>%
  print()

write_csv(pcdf, here("data", "processed", "pcdf_desde_2024.csv"))
