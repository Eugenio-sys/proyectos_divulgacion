# =============================================================================
# Grados conferidos del Bachillerato en Ciencias con concentración en Matemáticas
# UPR Río Piedras, años académicos 2021-22 a 2025-26 (2020-21 como referencia)
#
# Lee los conjuntos de datos del tablero "Grados Otorgados" (Degrees Awarded) de
# Administración Central (archivos Grados_confereidos_AAAA-AAAA.csv del Recinto
# de Río Piedras) y genera el libro de Excel con los resúmenes.
#
# El libro no contiene identificadores ni datos demográficos, de admisión o de
# promedio: de cada grado solo se conservan el año, la fecha, el programa, el
# campo Notes y el campo ElapsedPercent.
#
# Uso en RStudio: ajustar `carpeta` y `salida` y ejecutar el archivo completo.
# Uso en terminal: Rscript este_archivo.R carpeta_con_los_csv salida.xlsx
#
# Requiere R 4.0 o posterior y el paquete openxlsx: install.packages("openxlsx")
# El archivo está codificado en UTF-8.
# =============================================================================

library(openxlsx)

# ------------------------------------------------------------- Configuración
carpeta <- "."                                              # carpeta con los archivos Grados_confereidos_AAAA-AAAA.csv
salida  <- "Grados_conferidos_MATE_2021-22_a_2025-26.xlsx"  # libro de Excel que se genera
args <- commandArgs(trailingOnly = TRUE)                    # opcional: valores dados desde la terminal
if (length(args) >= 1) carpeta <- args[1]
if (length(args) >= 2) salida  <- args[2]

anios      <- c("2020-2021", "2021-2022", "2022-2023", "2023-2024", "2024-2025", "2025-2026")
quinquenio <- c("2021-22", "2022-23", "2023-24", "2024-25", "2025-26")   # periodo evaluado
anterior   <- "2020-21"                                                  # año de referencia

# Códigos de programa (campo SISCode) del bachillerato y su sigla.
codigos <- c("CN MATE BCN", "CN MATP BCN", "CN MATC BCN")
siglas  <- c("MATE", "MATP", "MATC")

tipo_mate <- "Bachillerato en Matemáticas"
tipo_otro <- "Otro grado del graduado"
grupo_fac <- "Facultad de Ciencias Naturales"
grupo_rec <- "Recinto de Río Piedras"

# Cifras de la DIIA que se cotejan (no proceden de los conjuntos de datos).
# Archivo S5, hoja "2015-16 al 2025-26", filas 39 (MATE) y 40 (MATP), columnas "Sum".
diia_s5 <- c("2020-21" = 5, "2021-22" = 6, "2022-23" = 4, "2023-24" = 2, "2024-25" = 0, "2025-26" = 2)
# Archivo S7, hoja "GraduaciónRecintoSubgraduado", celdas D19 a D23: graduados en
# cuatro años o menos de las cohortes 2018 a 2022.
s7_cohorte <- c(2018, 2019, 2020, 2021, 2022)
s7_cuatro  <- c(240, 377, 323, 309, 219)

url_tablero <- paste0("https://app.powerbi.com/view?r=eyJrIjoiMjBhMDc2MGUtZjg4ZC00MDExLTg4Y2MtNTE1MDRjMTE2YjA0IiwidCI6IjBkZmE1",
                      "ZGMwLTAzNmYtNDYxNS05OWU0LTk0YWY4MjJmMmI4NCIsImMiOjF9")
url_s5 <- "https://diia.uprrp.edu/wp-content/uploads/2026/08/S5-GradosConferidosSubgraduados-Rev.Agosto2026.xlsx"
url_s7 <- "https://diia.uprrp.edu/wp-content/uploads/2026/08/S7-CohortesSubgraduadosGraduacionRev.Agosto2026.xlsx"

# ------------------------------------------------------- 1. Lectura de datos
# Cada archivo viene en formato largo: dos columnas (ColumnName, Value) y 57
# filas por grado conferido. Se convierte a una tabla con una fila por grado.
leer_dataset <- function(archivo) {
  d <- read.csv(archivo, fileEncoding = "UTF-8-BOM", colClasses = "character",
                check.names = FALSE, na.strings = character(0))
  stopifnot(identical(names(d), c("ColumnName", "Value")))
  d$ColumnName <- trimws(d$ColumnName)
  d$Value      <- trimws(d$Value)
  inicio <- which(d$ColumnName == "Location")
  n_campos <- inicio[2] - inicio[1]
  campos <- d$ColumnName[seq_len(n_campos)]
  stopifnot(nrow(d) %% n_campos == 0,
            all(d$ColumnName == rep(campos, times = nrow(d) / n_campos)))
  m <- matrix(d$Value, ncol = n_campos, byrow = TRUE, dimnames = list(NULL, campos))
  as.data.frame(m, stringsAsFactors = FALSE, check.names = FALSE)
}

leer_anio <- function(anio) {
  archivo <- list.files(carpeta, pattern = paste0("Grados_confereidos_", anio, "\\.csv$"), full.names = TRUE)
  if (length(archivo) != 1) stop("Se esperaba un archivo Grados_confereidos_", anio, ".csv en ", carpeta)
  d <- leer_dataset(archivo)
  stopifnot(ncol(d) == 57,
            all(d[["Academic Year"]] == anio),
            all(d[["Location"]] == "Recinto Universitario de Rio Piedras"),
            all(grepl("^[0-9]+$", d[["ElapsedPercent"]])))
  # Solo se conservan los campos necesarios. El identificador se usa para
  # contar personas distintas y no se escribe en el libro.
  data.frame(
    anio     = paste0(substr(anio, 1, 5), substr(anio, 8, 9)),          # 2021-2022 -> 2021-22
    fecha    = d[["Date Received"]],
    sis      = d[["SISCode"]],
    nivel    = d[["Degree Level"]],
    programa = d[["Degree Program"]],
    facultad = d[["College"]],
    notas    = d[["Notes"]],
    tiempo   = as.integer(d[["ElapsedPercent"]]),
    id       = d[["Identifier"]],
    stringsAsFactors = FALSE
  )
}

grados <- do.call(rbind, lapply(anios, leer_anio))
grados$orden <- seq_len(nrow(grados))                 # orden de lectura, para desempatar

# --------------------------------------------------------- 2. Cálculos en R
# 2.1 Registros: grados del bachillerato y demás grados de esos graduados
es_mate <- grados$nivel == "Bach" & grados$sis %in% codigos
registros <- grados[grados$id %in% unique(grados$id[es_mate]), ]
registros$tipo <- ifelse(registros$nivel == "Bach" & registros$sis %in% codigos, tipo_mate, tipo_otro)
# Orden: año, fecha, código y orden de lectura (orden de caracteres, sin reglas de idioma).
registros <- registros[order(registros$anio, registros$fecha, registros$sis, registros$orden, method = "radix"), ]
rownames(registros) <- NULL
# Clave anónima por graduado, en orden de primera aparición.
registros$graduado <- sprintf("G-%02d", match(registros$id, unique(registros$id)))
nombre_nivel <- c(Bach = "Bachillerato", Master = "Maestría", Doctor = "Doctorado")
registros$nivel <- ifelse(registros$nivel %in% names(nombre_nivel), nombre_nivel[registros$nivel], registros$nivel)

# 2.2 Graduados del bachillerato: una fila por persona y año, con el mayor tiempo
mate <- registros[registros$tipo == tipo_mate, ]
graduados <- aggregate(tiempo ~ anio + graduado, data = mate, FUN = max)
categoria <- function(t) {
  ifelse(t == 0, "Sin dato", ifelse(t <= 100, "100 % o menos", ifelse(t == 125, "125 %",
  ifelse(t == 150, "150 %", "Más de 150 %"))))
}
categorias <- c("100 % o menos", "125 %", "150 %", "Más de 150 %", "Sin dato")
graduados$categoria <- factor(categoria(graduados$tiempo), levels = categorias)

# 2.3 Agregados de la Facultad de Ciencias Naturales y del Recinto (2021-22 a 2025-26):
# graduados de bachillerato por año y valor de ElapsedPercent. Cada persona cuenta
# una vez por año y grupo, con el mayor valor de sus grados de bachillerato.
agregar <- function(d, grupo) {
  p <- aggregate(tiempo ~ anio + id, data = d, FUN = max)
  a <- aggregate(id ~ anio + tiempo, data = p, FUN = length)
  names(a)[3] <- "graduados"
  a <- a[order(a$anio, a$tiempo), ]
  data.frame(anio = a$anio, grupo = grupo, tiempo = a$tiempo, graduados = a$graduados, stringsAsFactors = FALSE)
}
bach <- grados[grados$nivel == "Bach" & grados$anio %in% quinquenio, ]
agregados <- rbind(agregar(bach[bach$facultad == "Natural Sciences", ], grupo_fac), agregar(bach, grupo_rec))
rownames(agregados) <- NULL

cat("\nGrados del Bachillerato en Matemáticas por año académico y código (registros)\n")
print(table(mate$anio, factor(mate$sis, levels = codigos)))
cat("\nGraduados (personas distintas) por año académico y tiempo hasta el grado\n")
print(addmargins(table(graduados$anio, graduados$categoria)))
cat("\nGraduados de bachillerato de 2021-22 a 2025-26 por grupo y tiempo hasta el grado\n")
agregados$categoria <- factor(categoria(agregados$tiempo), levels = categorias)
print(addmargins(xtabs(graduados ~ grupo + categoria, data = agregados), 2))
agregados$categoria <- NULL
cat("\nOtros grados del Recinto de los graduados del bachillerato\n")
print(registros[registros$tipo == tipo_otro, c("anio", "fecha", "nivel", "sis", "graduado")], row.names = FALSE)

# ------------------------------------------------- 3. Libro de Excel
# Las hojas de resumen llevan fórmulas sobre las hojas "Registros" y "Agregados",
# de modo que Excel repite por su cuenta los cálculos de la parte 2.
n_reg <- nrow(registros); ult_r <- n_reg + 1          # última fila de datos en "Registros"
n_agr <- nrow(agregados); ult_a <- n_agr + 1          # última fila de datos en "Agregados"
rr <- function(col) sprintf("Registros!$%s$2:$%s$%d", col, col, ult_r)
ra <- function(col) sprintf("Agregados!$%s$2:$%s$%d", col, col, ult_a)
# Columnas de "Registros": A año, B fecha, C tipo de registro, D código, E nivel,
# F programa, G campo Notes, H tiempo (ElapsedPercent), I graduado (clave),
# J tiempo del graduado en el año, K registro principal del graduado en el año.
# Columnas de "Agregados": A año, B grupo, C tiempo, D graduados.

wb <- createWorkbook()
modifyBaseFont(wb, fontSize = 10, fontName = "Arial")
est_titulo  <- createStyle(fontName = "Arial", fontSize = 11, textDecoration = "bold")
est_encab   <- createStyle(fontName = "Arial", fontSize = 10, textDecoration = "bold", fgFill = "#F3F3F3",
                           halign = "center", valign = "center", wrapText = TRUE)
est_negrita <- createStyle(textDecoration = "bold")
est_numero  <- createStyle(numFmt = "#,##0")
est_entero  <- createStyle(numFmt = "0")
est_pct     <- createStyle(numFmt = "0.0%")
est_texto   <- createStyle(numFmt = "TEXT")
est_nota    <- createStyle(wrapText = TRUE, valign = "top")

fila <- function(hoja, valores, fila, col = 1) {
  writeData(wb, hoja, as.data.frame(t(valores), stringsAsFactors = FALSE), startCol = col,
            startRow = fila, colNames = FALSE)
}
encabezado <- function(hoja, fila, n_col) addStyle(wb, hoja, est_encab, rows = fila, cols = seq_len(n_col), gridExpand = TRUE)
negrita    <- function(hoja, filas, cols) addStyle(wb, hoja, est_negrita, rows = filas, cols = cols, gridExpand = TRUE, stack = TRUE)
numero     <- function(hoja, filas, cols, estilo = est_numero) addStyle(wb, hoja, estilo, rows = filas, cols = cols, gridExpand = TRUE, stack = TRUE)

# ---- Hoja "Por año"
h <- "Por año"
addWorksheet(wb, h)
writeData(wb, h, "Grados conferidos del Bachillerato en Ciencias con concentración en Matemáticas, por año académico",
          startRow = 1)
fila(h, c("Año académico", "MATE (Matemáticas)", "MATP (Matemáticas Puras)",
          "MATC (Matemáticas Computacionales y Estadísticas)", "Grados (registros)", "Graduados (estudiantes)",
          "Grados según la DIIA (archivo S5)", "Diferencia (graduados − DIIA)"), 2)
fila_anio <- function(i, etiqueta, anio) {
  writeData(wb, h, etiqueta, startRow = i, startCol = 1)
  for (j in seq_along(codigos)) {
    writeFormula(wb, h, sprintf('COUNTIFS(%s,"%s",%s,"%s")', rr("A"), anio, rr("D"), codigos[j]),
                 startCol = 1 + j, startRow = i)
  }
  writeFormula(wb, h, sprintf("SUM(B%d:D%d)", i, i), startCol = 5, startRow = i)
  writeFormula(wb, h, sprintf('SUMIFS(%s,%s,"%s")', rr("K"), rr("A"), anio), startCol = 6, startRow = i)
  writeData(wb, h, unname(diia_s5[anio]), startRow = i, startCol = 7)
  writeFormula(wb, h, sprintf("F%d-G%d", i, i), startCol = 8, startRow = i)
}
for (k in seq_along(quinquenio)) fila_anio(2 + k, quinquenio[k], quinquenio[k])
writeData(wb, h, "Total 2021-22 a 2025-26", startRow = 8)
for (j in 2:8) writeFormula(wb, h, sprintf("SUM(%s3:%s7)", LETTERS[j], LETTERS[j]), startCol = j, startRow = 8)
fila_anio(10, "2020-21 (año anterior al periodo)", anterior)
writeData(wb, h, paste0("Otros grados del Recinto obtenidos por los graduados del bachillerato de 2020-21 a 2025-26 ",
                        "(hoja “Registros”, tipo “", tipo_otro, "”)"), startRow = 12)
writeData(wb, h, "Grados (registros)", startRow = 13)
writeFormula(wb, h, sprintf('COUNTIFS(%s,"%s")', rr("C"), tipo_otro), startCol = 2, startRow = 13)
writeData(wb, h, paste0("Grados (registros): filas de la hoja “Registros” con tipo “", tipo_mate, "”. Graduados ",
                        "(estudiantes): personas distintas; quien recibe dos concentraciones el mismo año cuenta una ",
                        "vez (columna K de la hoja “Registros”)."), startRow = 15)
writeData(wb, h, paste0("DIIA: archivo “S5-GradosConferidosSubgraduados-Rev.Agosto2026.xlsx”, hoja “2015-16 al 2025-26”, ",
                        "filas 39 (MATE) y 40 (MATP), columnas “Sum”: U (2020-21), X (2021-22), AA (2022-23), AE ",
                        "(2023-24), AI (2024-25, sin valores) y AM (2025-26). ", url_s5), startRow = 16)
addStyle(wb, h, est_titulo, rows = 1, cols = 1)
encabezado(h, 2, 8)
negrita(h, 8, 1:8)
numero(h, c(3:8, 10, 13), 2:8)
setColWidths(wb, h, cols = 1:8, widths = c(30, 13, 13, 19, 12, 13, 14, 14))

# ---- Hoja "Tiempo hasta el grado"
h <- "Tiempo hasta el grado"
addWorksheet(wb, h)
cab <- c("100 % o menos", "125 %", "150 %", "Más de 150 %", "Sin dato", "Graduados", "Graduados con dato")
writeData(wb, h, paste0("Tiempo transcurrido hasta el grado de los graduados del Bachillerato en Matemáticas (campo ",
                        "ElapsedPercent del conjunto de datos)"), startRow = 1)
fila(h, c("Año académico", cab), 2)
filas <- 2 + seq_along(quinquenio)                     # filas 3 a 7
writeData(wb, h, quinquenio, startRow = 3, colNames = FALSE)
b <- sprintf("%s,$A%d,%s,1,%s,", rr("A"), filas, rr("K"), rr("J"))
writeFormula(wb, h, sprintf('COUNTIFS(%s">0",%s,"<=100")', b, rr("J")), startCol = 2, startRow = 3)
writeFormula(wb, h, sprintf("COUNTIFS(%s125)", b), startCol = 3, startRow = 3)
writeFormula(wb, h, sprintf("COUNTIFS(%s150)", b), startCol = 4, startRow = 3)
writeFormula(wb, h, sprintf('COUNTIFS(%s">150")', b), startCol = 5, startRow = 3)
writeFormula(wb, h, sprintf("COUNTIFS(%s0)", b), startCol = 6, startRow = 3)
writeFormula(wb, h, sprintf("SUM(B%d:F%d)", filas, filas), startCol = 7, startRow = 3)
writeFormula(wb, h, sprintf("SUM(B%d:E%d)", filas, filas), startCol = 8, startRow = 3)
writeData(wb, h, "Total 2021-22 a 2025-26", startRow = 8)
for (j in 2:8) writeFormula(wb, h, sprintf("SUM(%s3:%s7)", LETTERS[j], LETTERS[j]), startCol = j, startRow = 8)
writeData(wb, h, "Porcentaje de los graduados con dato", startRow = 9)
for (j in 2:5) writeFormula(wb, h, sprintf("%s8/$H8", LETTERS[j]), startCol = j, startRow = 9)

writeData(wb, h, paste0("Comparación con la Facultad de Ciencias Naturales y el Recinto: graduados de bachillerato de ",
                        "2021-22 a 2025-26"), startRow = 11)
fila(h, c("Grupo", cab), 12)
writeData(wb, h, tipo_mate, startRow = 13)
for (j in 2:8) writeFormula(wb, h, sprintf("%s8", LETTERS[j]), startCol = j, startRow = 13)
filas <- 14:15
writeData(wb, h, c(grupo_fac, grupo_rec), startRow = 14, colNames = FALSE)
b <- sprintf("%s,%s,$A%d,%s,", ra("D"), ra("B"), filas, ra("C"))
writeFormula(wb, h, sprintf('SUMIFS(%s">0",%s,"<=100")', b, ra("C")), startCol = 2, startRow = 14)
writeFormula(wb, h, sprintf("SUMIFS(%s125)", b), startCol = 3, startRow = 14)
writeFormula(wb, h, sprintf("SUMIFS(%s150)", b), startCol = 4, startRow = 14)
writeFormula(wb, h, sprintf('SUMIFS(%s">150")', b), startCol = 5, startRow = 14)
writeFormula(wb, h, sprintf("SUMIFS(%s0)", b), startCol = 6, startRow = 14)
writeFormula(wb, h, sprintf("SUM(B%d:F%d)", filas, filas), startCol = 7, startRow = 14)
writeFormula(wb, h, sprintf("SUM(B%d:E%d)", filas, filas), startCol = 8, startRow = 14)
writeData(wb, h, "Porcentaje de los graduados con dato", startRow = 16)
writeData(wb, h, c(tipo_mate, grupo_fac, grupo_rec), startRow = 17, colNames = FALSE)
for (j in 2:5) writeFormula(wb, h, sprintf("%s%d/$H%d", LETTERS[j], 13:15, 13:15), startCol = j, startRow = 17)

writeData(wb, h, paste0("Cotejo con el archivo S7 de la DIIA (Recinto): graduados con 100 % o menos frente a graduados ",
                        "de la cohorte en cuatro años o menos"), startRow = 21)
fila(h, c("Año académico", "Graduados del Recinto con 100 % o menos (conjunto de datos)",
          "Cohorte que cumple cuatro años", "Graduados de la cohorte en 4 años o menos (DIIA, archivo S7)",
          "Diferencia (conjunto de datos − DIIA)"), 22)
filas <- 22 + seq_along(quinquenio)                    # filas 23 a 27
writeData(wb, h, quinquenio, startRow = 23, colNames = FALSE)
writeFormula(wb, h, sprintf('SUMIFS(%s,%s,$A%d,%s,"%s",%s,">0",%s,"<=100")', ra("D"), ra("A"), filas, ra("B"),
                            grupo_rec, ra("C"), ra("C")), startCol = 2, startRow = 23)
writeData(wb, h, s7_cohorte, startRow = 23, startCol = 3, colNames = FALSE)
writeData(wb, h, s7_cuatro, startRow = 23, startCol = 4, colNames = FALSE)
writeFormula(wb, h, sprintf("B%d-D%d", filas, filas), startCol = 5, startRow = 23)
writeData(wb, h, paste0("Tiempo del graduado: mayor valor de ElapsedPercent entre sus grados de bachillerato del grupo ",
                        "en el año (columna J de la hoja “Registros” para Matemáticas; hoja “Agregados” para la ",
                        "Facultad y el Recinto). “Sin dato”: el campo vale 0."), startRow = 29)
writeData(wb, h, paste0("DIIA: archivo “S7-CohortesSubgraduadosGraduacionRev.Agosto2026.xlsx”, hoja ",
                        "“GraduaciónRecintoSubgraduado”, columna D (“Se graduaron en 4 años”), filas 19 a 23 (cohortes ",
                        "2018 a 2022). ", url_s7), startRow = 30)
writeData(wb, h, paste0("El tablero no define el campo ElapsedPercent y el cotejo no coincide con el archivo S7; por ",
                        "eso las comparaciones se hacen solo dentro del conjunto de datos. Véase la hoja “Notas”."),
          startRow = 31)
addStyle(wb, h, est_titulo, rows = 1, cols = 1)
encabezado(h, 2, 8); encabezado(h, 12, 8); encabezado(h, 22, 5)
negrita(h, 8, 1:8)
negrita(h, c(11, 16, 21), 1)
numero(h, c(3:8, 13:15), 2:8)
numero(h, c(9, 17:19), 2:5, est_pct)
numero(h, 23:27, c(2, 4, 5))
numero(h, 23:27, 3, est_entero)
setColWidths(wb, h, cols = 1:8, widths = c(34, 16, 12, 16, 14, 12, 12, 13))

# ---- Hoja "Campo Notes"
h <- "Campo Notes"
addWorksheet(wb, h)
valores_notes <- c("Same program", "Diferent program")
writeData(wb, h, "Grados del Bachillerato en Matemáticas según el campo Notes del conjunto de datos (registros)",
          startRow = 1)
fila(h, c("Año académico", paste0(rep(siglas, each = 2), ": ", rep(valores_notes, times = 3)), "Total"), 2)
fila_notes <- function(i, etiqueta, anio) {
  writeData(wb, h, etiqueta, startRow = i, startCol = 1)
  j <- 2
  for (sis in codigos) for (v in valores_notes) {
    writeFormula(wb, h, sprintf('COUNTIFS(%s,"%s",%s,"%s",%s,"%s")', rr("A"), anio, rr("D"), sis, rr("G"), v),
                 startCol = j, startRow = i)
    j <- j + 1
  }
  writeFormula(wb, h, sprintf("SUM(B%d:G%d)", i, i), startCol = 8, startRow = i)
}
for (k in seq_along(quinquenio)) fila_notes(2 + k, quinquenio[k], quinquenio[k])
writeData(wb, h, "Total 2021-22 a 2025-26", startRow = 8)
for (j in 2:8) writeFormula(wb, h, sprintf("SUM(%s3:%s7)", LETTERS[j], LETTERS[j]), startCol = j, startRow = 8)
fila_notes(10, "2020-21 (año anterior al periodo)", anterior)
writeData(wb, h, paste0("El tablero no define el campo Notes, que toma los valores “Same program” y “Diferent program” ",
                        "(así escrito). Su significado está pendiente de confirmar; véase la hoja “Notas”."),
          startRow = 12)
addStyle(wb, h, est_titulo, rows = 1, cols = 1)
encabezado(h, 2, 8)
negrita(h, 8, 1:8)
numero(h, c(3:8, 10), 2:8)
setColWidths(wb, h, cols = 1:8, widths = c(30, 12, 12, 12, 12, 12, 12, 10))

# ---- Hoja "Registros": un grado por fila
h <- "Registros"
addWorksheet(wb, h)
tabla <- registros[, c("anio", "fecha", "tipo", "sis", "nivel", "programa", "notas", "tiempo", "graduado")]
names(tabla) <- c("Año académico", "Fecha del grado", "Tipo de registro", "Código del programa (SISCode)", "Nivel",
                  "Programa (Degree Program)", "Campo Notes", "Tiempo transcurrido (%) (ElapsedPercent)",
                  "Graduado (clave)")
writeData(wb, h, tabla, startRow = 1)
fila(h, c("Tiempo del graduado en el año (%)", "Registro principal del graduado en el año"), 1, col = 10)
i <- 2:ult_r
writeFormula(wb, h, sprintf(paste0('IF(C%d="%s",SUMPRODUCT(MAX(($A$2:$A$%d=A%d)*($I$2:$I$%d=I%d)*($C$2:$C$%d="%s")',
                                   '*$H$2:$H$%d)),0)'), i, tipo_mate, ult_r, i, ult_r, i, ult_r, tipo_mate, ult_r),
             startCol = 10, startRow = 2)
writeFormula(wb, h, sprintf('IF(C%d="%s",IF(COUNTIFS($A$2:A%d,A%d,$I$2:I%d,I%d,$C$2:C%d,"%s")=1,1,0),0)',
                            i, tipo_mate, i, i, i, i, i, tipo_mate), startCol = 11, startRow = 2)
encabezado(h, 1, 11)
addStyle(wb, h, est_texto, rows = i, cols = 2, gridExpand = TRUE, stack = TRUE)
setColWidths(wb, h, cols = 1:11, widths = c(13, 13, 27, 17, 13, 62, 17, 16, 11, 15, 15))
freezePane(wb, h, firstRow = TRUE)

# ---- Hoja "Agregados": graduados de bachillerato por año, grupo y tiempo
h <- "Agregados"
addWorksheet(wb, h)
tabla <- agregados
names(tabla) <- c("Año académico", "Grupo", "Tiempo transcurrido (%) (ElapsedPercent)", "Graduados")
writeData(wb, h, tabla, startRow = 1)
encabezado(h, 1, 4)
numero(h, 2:ult_a, 4)
setColWidths(wb, h, cols = 1:4, widths = c(13, 30, 18, 12))
freezePane(wb, h, firstRow = TRUE)

# ---- Hoja "Notas"
h <- "Notas"
addWorksheet(wb, h)
notas <- c(
  "Notas metodológicas",
  paste0("Fuente. Administración Central de la Universidad de Puerto Rico, tablero “Grados Otorgados” (Degrees ",
         "Awarded), pestaña “Dataset”: archivos del Recinto Universitario de Río Piedras ",
         "“Grados_confereidos_2020-2021.csv” a “Grados_confereidos_2025-2026.csv”, descargados el 30 de noviembre de ",
         "2026. Tablero: ", url_tablero),
  paste0("Alcance. Grados de bachillerato con código de programa (campo SISCode) CN MATE BCN, CN MATP BCN o CN MATC ",
         "BCN: Matemáticas, Matemáticas Puras y Matemáticas Computacionales y Estadísticas. El periodo evaluado es ",
         "2021-22 a 2025-26; el año 2020-21 se incluye como referencia."),
  paste0("Unidad. Cada fila de la hoja “Registros” es un grado conferido. Un estudiante que recibe dos ",
         "concentraciones tiene dos filas. La columna “Graduado (clave)” sustituye el identificador del conjunto de ",
         "datos por una clave anónima; la columna K vale 1 en el primer grado de cada graduado en el año, de modo que ",
         "su suma cuenta graduados. El libro no contiene identificadores ni datos demográficos, de admisión o de ",
         "promedio."),
  paste0("Otros grados. La hoja “Registros” incluye, con tipo “Otro grado del graduado”, los demás grados del Recinto ",
         "que figuran en los archivos para los graduados del bachillerato."),
  paste0("Tiempo hasta el grado. Campo ElapsedPercent. El tablero no lo define. Solo tiene valores en los grados de ",
         "bachillerato y estos son múltiplos de 25 (75, 100, 125, 150, …); el 0 se trata como “sin dato”. Se ",
         "interpreta como el tiempo transcurrido hasta el grado en porcentaje de la duración normal del programa, ",
         "cuatro años: 100, 125 y 150 equivalen a cuatro, cinco y seis años. Pendiente de confirmar con ",
         "Administración Central."),
  paste0("Cotejo del tiempo hasta el grado. En el Recinto, los graduados con 100 % o menos que registra el conjunto ",
         "de datos no coinciden con los graduados en cuatro años o menos de las cohortes correspondientes del archivo ",
         "S7 de la DIIA (hoja “Tiempo hasta el grado”, filas 23 a 27). Por eso el campo se usa solo para comparar ",
         "grupos dentro del conjunto de datos."),
  paste0("Agregados. La hoja “Agregados” cuenta, para la Facultad de Ciencias Naturales (campo College igual a ",
         "“Natural Sciences”) y para el Recinto, los graduados de bachillerato de 2021-22 a 2025-26 por año y valor ",
         "de ElapsedPercent. Cada estudiante cuenta una vez por año y grupo, con el mayor valor de sus grados de ",
         "bachillerato. La calcula el programa en R a partir de los archivos; no contiene registros individuales."),
  paste0("Campo Notes. Toma los valores “Same program” y “Diferent program”. El tablero no lo define. Todos los ",
         "grados con código MATP o MATC llevan “Diferent program”; los de código MATE llevan “Same program”, salvo ",
         "uno de 2020-21 y uno de 2022-23. Pendiente de confirmar su significado con Administración Central."),
  paste0("Cotejo con la DIIA. El archivo S5 de la DIIA cuenta 6, 4, 2, 0 y 2 grados de 2021-22 a 2025-26 (14) y 5 en ",
         "2020-21. El conjunto de datos registra 6, 4, 2, 1 y 2 graduados (15) y 4 en 2020-21. En 2021-22 los 8 ",
         "registros corresponden a 6 graduados: dos recibieron las concentraciones MATP y MATC, y el archivo S5 no ",
         "cuenta los grados MATC. En 2024-25 el conjunto de datos registra un grado (27 de mayo de 2025) que el ",
         "archivo S5 no incluye. En 2020-21 el archivo S5 cuenta un grado MATE más que el conjunto de datos."),
  "Pendiente. Confirmar con la Oficina del Registrador y la DIIA el grado de 2024-25 y la diferencia de 2020-21."
)
writeData(wb, h, notas, startRow = 1, colNames = FALSE)
addStyle(wb, h, est_nota, rows = seq_along(notas), cols = 1)
addStyle(wb, h, createStyle(fontName = "Arial", fontSize = 11, textDecoration = "bold", wrapText = TRUE,
                            valign = "top"), rows = 1, cols = 1)
setColWidths(wb, h, cols = 1, widths = 110)

saveWorkbook(wb, salida, overwrite = TRUE)
cat("\nLibro guardado en:", normalizePath(salida), "\n")

# ----------------------------------------- 4. Cifras de control
# Totales obtenidos con los archivos descargados el 30 de noviembre de 2026.
en_quinquenio <- graduados$anio %in% quinquenio
control <- c(registros = 22, grados = 17, graduados = 15, con_100_o_menos = 1, con_125 = 5, con_150 = 7,
             sin_dato = 2, facultad = 1803, recinto = 7520)
obtenido <- c(registros = n_reg,
              grados = sum(mate$anio %in% quinquenio),
              graduados = sum(en_quinquenio),
              con_100_o_menos = sum(graduados$categoria[en_quinquenio] == "100 % o menos"),
              con_125 = sum(graduados$categoria[en_quinquenio] == "125 %"),
              con_150 = sum(graduados$categoria[en_quinquenio] == "150 %"),
              sin_dato = sum(graduados$categoria[en_quinquenio] == "Sin dato"),
              facultad = sum(agregados$graduados[agregados$grupo == grupo_fac]),
              recinto = sum(agregados$graduados[agregados$grupo == grupo_rec]))
if (all(obtenido == control)) {
  cat("Las cifras de control coinciden con las del 30 de noviembre de 2026.\n")
} else {
  warning("Las cifras de control difieren de las del 30 de noviembre de 2026: ",
          paste(names(obtenido), obtenido, sep = " = ", collapse = "; "),
          ". Es lo esperable si los archivos se descargaron en otra fecha.")
}
