# =============================================================================
# Secciones de cursos MATE del Departamento de Matemáticas, UPR Río Piedras
# Años académicos 2021-22 a 2025-26
#
# Lee los conjuntos de datos del tablero "Secciones de Cursos" de Administración
# Central (archivos Cursos_AAAA-AAAA.csv del Recinto de Río Piedras), clasifica
# cada sección y genera el libro de Excel con los resúmenes.
#
# Uso en RStudio: ajustar `carpeta` y `salida` y ejecutar el archivo completo.
# Uso en terminal: Rscript este_archivo.R carpeta_con_los_csv salida.xlsx
#
# Requiere R 4.0 o posterior y el paquete openxlsx: install.packages("openxlsx")
# El archivo está codificado en UTF-8.
# =============================================================================

library(openxlsx)

# ------------------------------------------------------------- Configuración
carpeta <- "."                                        # carpeta con los cinco archivos Cursos_AAAA-AAAA.csv
salida  <- "Secciones_MATE_2021-22_a_2025-26.xlsx"    # libro de Excel que se genera
args <- commandArgs(trailingOnly = TRUE)              # opcional: valores dados desde la terminal
if (length(args) >= 1) carpeta <- args[1]
if (length(args) >= 2) salida  <- args[2]

anios <- c("2021-2022", "2022-2023", "2023-2024", "2024-2025", "2025-2026")

# Clasificación de los cursos subgraduados. Los que no figuran en estas dos
# listas se consideran propios del bachillerato.
educacion_general <- c("MATE3105", "MATE3018", "MATE3019", "MATE3036", "MATE3041", "MATE3042")
servicio          <- c("MATE3001", "MATE3171", "MATE3172", "MATE3026", "MATE3151", "MATE3152",
                       "MATE3163")

grupos   <- c("Educación general", "Servicio a otros programas", "Propias del bachillerato")
periodos <- c("Primer semestre", "Segundo semestre", "Verano")

# Un identificador de docente que figura en secciones de más de este número de
# departamentos del mismo archivo se trata como genérico (docente no identificado).
max_departamentos_por_docente <- 10

# Nombramiento del docente según el campo Instructor Employment Category; los
# demás valores del campo figuran como "No definido".
nombramientos <- c("Fulltime-Regular" = "Regular a tiempo completo", "Fulltime-Temporary" = "Temporero a tiempo completo",
                   "Parttime-Temporary" = "Temporero a tiempo parcial", "Estudiante Semestre" = "Estudiante",
                   "Estudiante Verano" = "Estudiante")
lista_nombramientos <- c("Regular a tiempo completo", "Temporero a tiempo completo", "Temporero a tiempo parcial",
                         "Estudiante", "No definido")
lista_grados <- c("Doctorado", "Maestría", "No definido")
sin_docente  <- "Sin docente identificado"

url_tablero <- paste0("https://app.powerbi.com/view?r=eyJrIjoiNTRhZWZjNWUtODU2Ny00ZDM0LThhYTYtZDcyY2VlMGI2NjZkIiwidCI6IjBkZmE1",
                      "ZGMwLTAzNmYtNDYxNS05OWU0LTk0YWY4MjJmMmI4NCIsImMiOjF9")
url_horario_c52 <- "https://math.uprrp.edu/wp-content/uploads/2026/01/horarioC52_v2.pdf"
url_horario_c41 <- "https://math.uprrp.edu/wp-content/uploads/2024/05/Horario_2024_2025_1.pdf"
url_programa    <- "https://math.uprrp.edu/undergraduate-program/"

# ------------------------------------------------------- 1. Lectura de datos
# Cada archivo viene en formato largo: dos columnas (ColumnName, Value) y 29
# filas por sección. Se convierte a una tabla con una fila por sección.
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

nombre_periodo <- function(sesion) {
  p <- rep(NA_character_, length(sesion))
  p[grepl("First Semester|1st Semester", sesion)]  <- "Primer semestre"
  p[grepl("Second Semester|2nd Semester", sesion)] <- "Segundo semestre"
  p[grepl("Summer", sesion)]                       <- "Verano"
  p[grepl("Trimester", sesion)]                    <- "Trimestre"
  stopifnot(!anyNA(p))
  p
}

leer_anio <- function(anio) {
  archivo <- list.files(carpeta, pattern = paste0("Cursos_", anio, "\\.csv$"), full.names = TRUE)
  if (length(archivo) != 1) stop("Se esperaba un archivo Cursos_", anio, ".csv en ", carpeta)
  d <- leer_dataset(archivo)
  stopifnot(all(d[["Academic Year"]] == anio),
            all(d[["Location"]] == "Recinto Universitario de Rio Piedras"))

  # Identificadores genéricos: figuran en demasiados departamentos del recinto.
  es_numero <- grepl("^[0-9]+$", d[["Instructor Id"]])
  n_dep <- tapply(d[["Department"]][es_numero], d[["Instructor Id"]][es_numero],
                  function(x) length(unique(x)))
  genericos <- names(n_dep)[n_dep > max_departamentos_por_docente]

  # Cursos MATE del Departamento de Matemáticas.
  d <- d[d[["Department"]] == "Matematicas" & startsWith(d[["Course"]], "MATE"), ]
  stopifnot(all(d[["Course Level"]] %in% c("Undergraduate", "Graduate")))

  identificado <- grepl("^[0-9]+$", d[["Instructor Id"]]) & !(d[["Instructor Id"]] %in% genericos)
  regular      <- grepl("^(0[0-9][0-9]|0U1)$", d[["Section"]])
  subgraduado  <- d[["Course Level"]] == "Undergraduate"
  categoria    <- d[["Instructor Employment Category"]]
  rango        <- d[["Instructor Grade"]]                 # el último componente es el grado académico

  data.frame(
    anio        = paste0(substr(anio, 1, 5), substr(anio, 8, 9)),       # 2021-2022 -> 2021-22
    periodo     = nombre_periodo(d[["Academic Session"]]),
    curso       = paste(substr(d[["Course"]], 1, 4), substr(d[["Course"]], 5, 20)),
    seccion     = d[["Section"]],
    grupo       = ifelse(!subgraduado, "Graduado",
                  ifelse(d[["Course"]] %in% educacion_general, grupos[1],
                  ifelse(d[["Course"]] %in% servicio, grupos[2], grupos[3]))),
    tipo        = ifelse(regular, "Regular",
                  ifelse(identificado, "Especial con docente", "Especial sin docente")),
    estudiantes = as.integer(d[["Students"]]),
    bajas       = as.integer(d[["Withdraws"]]),
    nivel       = ifelse(subgraduado, "Subgraduado", "Graduado"),
    actividad   = d[["Activity"]],
    id_docente  = ifelse(identificado, d[["Instructor Id"]], NA_character_),
    sesion      = d[["Academic Session"]],
    archivo     = paste0("Cursos_", anio, ".csv"),
    nombramiento  = ifelse(!identificado, sin_docente,
                    ifelse(categoria %in% names(nombramientos), unname(nombramientos[categoria]), "No definido")),
    grado_docente = ifelse(!identificado, sin_docente,
                    ifelse(grepl("\\.DOCTORADO$", rango), "Doctorado",
                    ifelse(grepl("\\.MAESTRIA$", rango), "Maestría", "No definido"))),
    stringsAsFactors = FALSE
  )
}

secciones <- do.call(rbind, lapply(anios, leer_anio))
stopifnot(all(secciones$periodo %in% periodos), !anyNA(secciones$estudiantes))

# Orden: año, periodo, curso y sección (orden de caracteres, sin reglas de idioma).
secciones <- secciones[order(secciones$anio, match(secciones$periodo, periodos),
                             secciones$curso, secciones$seccion, method = "radix"), ]
rownames(secciones) <- NULL

# Clave anónima por docente, en orden de primera aparición.
ids <- unique(secciones$id_docente[!is.na(secciones$id_docente)])
secciones$docente <- ifelse(is.na(secciones$id_docente), "No identificado",
                            sprintf("D-%03d", match(secciones$id_docente, ids)))
secciones$id_docente <- NULL

# --------------------------------------------------------- 2. Cálculos en R
# Los resúmenes cuentan las secciones con código regular (001 a 015, 023, 033 y
# 0U1). Los resúmenes por año y por curso suman el primer y el segundo semestre.
cero <- function(x) { x[is.na(x)] <- 0L; x }
etiquetas_anio <- unique(secciones$anio)

regulares <- secciones[secciones$tipo == "Regular", ]
sub_sem   <- regulares[regulares$nivel == "Subgraduado" & regulares$periodo != "Verano", ]
sub_sem$grupo <- factor(sub_sem$grupo, levels = grupos)

# 2.1 Por año académico y grupo de cursos
anio_secciones  <- cero(tapply(sub_sem$estudiantes, list(sub_sem$anio, sub_sem$grupo), length))
anio_matriculas <- cero(tapply(sub_sem$estudiantes, list(sub_sem$anio, sub_sem$grupo), sum))

# 2.2 Por curso y año académico
curso_secciones  <- cero(tapply(sub_sem$estudiantes, list(sub_sem$curso, sub_sem$anio), length))
curso_matriculas <- cero(tapply(sub_sem$estudiantes, list(sub_sem$curso, sub_sem$anio), sum))
cursos <- unique(sub_sem[order(sub_sem$grupo, sub_sem$curso, method = "radix"), c("curso", "grupo")])
cursos$grupo <- as.character(cursos$grupo)
rownames(cursos) <- NULL

# 2.3 Por periodo académico: secciones, matrículas y docentes
distintos <- function(x) length(unique(x[x != "No identificado"]))
clave_periodo <- unique(regulares[, c("anio", "periodo")])
rownames(clave_periodo) <- NULL
por_periodo <- do.call(rbind, lapply(seq_len(nrow(clave_periodo)), function(i) {
  s <- regulares[regulares$anio == clave_periodo$anio[i] & regulares$periodo == clave_periodo$periodo[i], ]
  u <- s[s$nivel == "Subgraduado", ]
  g <- s[s$nivel == "Graduado", ]
  data.frame(anio = clave_periodo$anio[i], periodo = clave_periodo$periodo[i],
             secciones_subgraduadas = nrow(u), matriculas_subgraduadas = sum(u$estudiantes),
             secciones_graduadas = nrow(g), matriculas_graduadas = sum(g$estudiantes),
             secciones_mate = nrow(s),
             docentes = distintos(s$docente), docentes_subgraduadas = distintos(u$docente),
             sin_docente = sum(s$docente == "No identificado"), stringsAsFactors = FALSE)
}))

# 2.4 Todos los registros por tipo de sección
tipos <- c("Regular", "Especial con docente", "Especial sin docente")
secciones$tipo_f <- factor(secciones$tipo, levels = tipos)
tipo_registros  <- cero(tapply(secciones$estudiantes, list(secciones$anio, secciones$tipo_f), length))
tipo_matriculas <- cero(tapply(secciones$estudiantes, list(secciones$anio, secciones$tipo_f), sum))
secciones$tipo_f <- NULL

# 2.5 Secciones regulares subgraduadas según el nombramiento y el grado del docente
sub_sem$nombramiento_f <- factor(sub_sem$nombramiento, levels = c(lista_nombramientos, sin_docente))
sub_sem$grado_f        <- factor(sub_sem$grado_docente, levels = c(lista_grados, sin_docente))
grupo_nombramiento <- table(sub_sem$grupo, sub_sem$nombramiento_f)
grupo_grado        <- table(sub_sem$grupo, sub_sem$grado_f)

# 2.6 Docentes identificados por periodo y nombramiento: cada docente cuenta una
# vez por periodo, con los datos de su primera sección regular.
primera <- regulares[regulares$docente != "No identificado" &
                     !duplicated(regulares[, c("anio", "periodo", "docente")]), ]
primera$periodo_f <- factor(paste(primera$anio, primera$periodo),
                            levels = paste(clave_periodo$anio, clave_periodo$periodo))
docentes_nombramiento <- table(primera$periodo_f, factor(primera$nombramiento, levels = lista_nombramientos))
docentes_grado        <- table(primera$periodo_f, factor(primera$grado_docente, levels = lista_grados))

# 2.7 Oferta de cada curso subgraduado por semestre
semestres <- data.frame(anio = rep(etiquetas_anio, each = 2), periodo = rep(periodos[1:2], times = length(etiquetas_anio)),
                        stringsAsFactors = FALSE)
sub_sem$semestre_f <- factor(paste(sub_sem$anio, sub_sem$periodo), levels = paste(semestres$anio, semestres$periodo))
oferta <- table(factor(sub_sem$curso, levels = cursos$curso), sub_sem$semestre_f)

cat("\nSecciones regulares subgraduadas por año académico y grupo (primer y segundo semestre)\n")
print(addmargins(anio_secciones))
cat("\nMatrículas en esas secciones\n")
print(addmargins(anio_matriculas))
cat("\nSecciones regulares, matrículas y docentes por periodo académico\n")
print(por_periodo, row.names = FALSE)
cat("\nRegistros por tipo de sección (todos los periodos y niveles)\n")
print(addmargins(tipo_registros))
cat("\nSecciones regulares subgraduadas por grupo y nombramiento del docente (primer y segundo semestre)\n")
print(addmargins(grupo_nombramiento))
cat("\nSecciones regulares subgraduadas por grupo y grado académico del docente\n")
print(addmargins(grupo_grado))
cat("\nDocentes identificados por periodo y nombramiento\n")
print(addmargins(docentes_nombramiento, 2))
cat("\nSemestres con oferta de cada curso subgraduado (de 10)\n")
print(rowSums(oferta > 0))

# ------------------------------------------------- 3. Libro de Excel
# Las hojas de resumen llevan fórmulas sobre la hoja "Secciones", de modo que
# Excel repite por su cuenta los cálculos de la parte 2.
n_reg  <- nrow(secciones)
ultima <- n_reg + 1                                    # última fila de datos en "Secciones"
rng <- function(col) sprintf("Secciones!$%s$2:$%s$%d", col, col, ultima)
# Columnas de "Secciones": A año, B periodo, C curso, D sección, E grupo, F tipo,
# G estudiantes, H bajas, I nivel, J actividad, K docente, L sesión, M archivo,
# N y O marcan la primera sección regular de cada docente en el periodo,
# P nombramiento del docente, Q grado académico del docente.

wb <- createWorkbook()
modifyBaseFont(wb, fontSize = 10, fontName = "Arial")
est_titulo  <- createStyle(fontName = "Arial", fontSize = 11, textDecoration = "bold")
est_encab   <- createStyle(fontName = "Arial", fontSize = 10, textDecoration = "bold", fgFill = "#F3F3F3",
                           halign = "center", valign = "center", wrapText = TRUE)
est_negrita <- createStyle(textDecoration = "bold")
est_numero  <- createStyle(numFmt = "#,##0")
est_texto   <- createStyle(numFmt = "TEXT")
est_nota    <- createStyle(wrapText = TRUE, valign = "top")

fila <- function(hoja, valores, fila, col = 1) {
  writeData(wb, hoja, as.data.frame(t(valores), stringsAsFactors = FALSE), startCol = col,
            startRow = fila, colNames = FALSE)
}
formato <- function(hoja, fila_encab, n_col, anchos, ultima_fila = NULL, cols_num = NULL, titulo = TRUE) {
  if (titulo) addStyle(wb, hoja, est_titulo, rows = 1, cols = 1)
  addStyle(wb, hoja, est_encab, rows = fila_encab, cols = seq_len(n_col), gridExpand = TRUE)
  setColWidths(wb, hoja, cols = seq_along(anchos), widths = anchos)
  if (!is.null(ultima_fila)) {
    addStyle(wb, hoja, est_numero, rows = (fila_encab + 1):ultima_fila, cols = cols_num,
             gridExpand = TRUE, stack = TRUE)
  }
}

# ---- Hoja "Por año"
h <- "Por año"
addWorksheet(wb, h)
writeData(wb, h, paste("Secciones regulares y matrículas de los cursos MATE subgraduados, por año académico",
                       "(primer y segundo semestre)"), startRow = 1)
fila(h, c("Año académico", "Educación general: secciones", "Educación general: matrículas",
          "Servicio a otros programas: secciones", "Servicio a otros programas: matrículas",
          "Propias del bachillerato: secciones", "Propias del bachillerato: matrículas",
          "Total: secciones", "Total: matrículas"), 2)
filas <- 2 + seq_along(etiquetas_anio)                 # filas 3 a 7
writeData(wb, h, etiquetas_anio, startRow = 3, colNames = FALSE)
for (k in seq_along(grupos)) {
  crit <- sprintf('%s,$A%d,%s,"%s",%s,"Regular",%s,"<>Verano"', rng("A"), filas, rng("E"), grupos[k],
                  rng("F"), rng("B"))
  writeFormula(wb, h, sprintf("COUNTIFS(%s)", crit), startCol = 2 * k, startRow = 3)
  writeFormula(wb, h, sprintf("SUMIFS(%s,%s)", rng("G"), crit), startCol = 2 * k + 1, startRow = 3)
}
writeFormula(wb, h, sprintf("B%d+D%d+F%d", filas, filas, filas), startCol = 8, startRow = 3)
writeFormula(wb, h, sprintf("C%d+E%d+G%d", filas, filas, filas), startCol = 9, startRow = 3)
writeData(wb, h, "Total", startRow = 8)
for (j in 2:9) writeFormula(wb, h, sprintf("SUM(%s3:%s7)", LETTERS[j], LETTERS[j]), startCol = j, startRow = 8)
writeData(wb, h, paste("Educación general: MATE 3105, 3018, 3019, 3036, 3041 y 3042. Servicio a otros programas:",
                       "MATE 3001, 3171, 3172, 3026, 3151, 3152 y 3163. Propias del bachillerato: los demás cursos",
                       "MATE subgraduados."), startRow = 10)
writeData(wb, h, paste("Cuenta las secciones con código regular (001 a 015, 023, 033 y 0U1) de la hoja “Secciones”;",
                       "las definiciones están en la hoja “Notas”."), startRow = 11)
formato(h, 2, 9, c(16, 12, 12, 12, 12, 12, 12, 11, 11), ultima_fila = 8, cols_num = 2:9)
addStyle(wb, h, est_negrita, rows = 8, cols = 1:9, gridExpand = TRUE, stack = TRUE)

# ---- Hoja "Por semestre"
h <- "Por semestre"
addWorksheet(wb, h)
writeData(wb, h, paste("Secciones regulares, matrículas y docentes de los cursos MATE del Departamento,",
                       "por periodo académico"), startRow = 1)
fila(h, c("Año académico", "Periodo", "Secciones subgraduadas", "Matrículas subgraduadas", "Secciones graduadas",
          "Matrículas graduadas", "Secciones MATE (total)", "Docentes identificados",
          "Docentes identificados en secciones subgraduadas", "Secciones sin docente identificado"), 2)
n_per <- nrow(clave_periodo)
filas <- 2 + seq_len(n_per)
writeData(wb, h, clave_periodo, startRow = 3, colNames = FALSE)
base <- sprintf("%s,$A%d,%s,$B%d", rng("A"), filas, rng("B"), filas)
reg  <- sprintf('%s,%s,"Regular"', base, rng("F"))
writeFormula(wb, h, sprintf('COUNTIFS(%s,%s,"Subgraduado")', reg, rng("I")), startCol = 3, startRow = 3)
writeFormula(wb, h, sprintf('SUMIFS(%s,%s,%s,"Subgraduado")', rng("G"), reg, rng("I")), startCol = 4, startRow = 3)
writeFormula(wb, h, sprintf('COUNTIFS(%s,%s,"Graduado")', reg, rng("I")), startCol = 5, startRow = 3)
writeFormula(wb, h, sprintf('SUMIFS(%s,%s,%s,"Graduado")', rng("G"), reg, rng("I")), startCol = 6, startRow = 3)
writeFormula(wb, h, sprintf("C%d+E%d", filas, filas), startCol = 7, startRow = 3)
writeFormula(wb, h, sprintf("SUMIFS(%s,%s)", rng("N"), base), startCol = 8, startRow = 3)
writeFormula(wb, h, sprintf("SUMIFS(%s,%s)", rng("O"), base), startCol = 9, startRow = 3)
writeFormula(wb, h, sprintf('COUNTIFS(%s,%s,"No identificado")', reg, rng("K")), startCol = 10, startRow = 3)
writeData(wb, h, paste("Docentes identificados: claves distintas de la columna “Docente (clave)” entre las secciones",
                       "regulares del periodo (suma de las columnas N y O de la hoja “Secciones”). El archivo de",
                       "2021-2022 no contiene sesión de verano."), startRow = 2 + n_per + 2)
formato(h, 2, 10, c(14, 17, 13, 13, 12, 12, 12, 13, 16, 14), ultima_fila = 2 + n_per, cols_num = 3:10)

# ---- Hojas "Secciones por curso" y "Matrículas por curso"
n_cur <- nrow(cursos)
filas <- 2 + seq_len(n_cur)
for (h in c("Secciones por curso", "Matrículas por curso")) {
  contar <- h == "Secciones por curso"
  addWorksheet(wb, h)
  writeData(wb, h, if (contar)
    paste("Secciones regulares de los cursos MATE subgraduados, por curso y año académico",
          "(primer y segundo semestre)") else
    paste("Matrículas en secciones regulares de los cursos MATE subgraduados, por curso y año académico",
          "(primer y segundo semestre)"), startRow = 1)
  fila(h, c("Curso", "Grupo", etiquetas_anio, "Total"), 2)
  writeData(wb, h, cursos, startRow = 3, colNames = FALSE)
  for (j in seq_along(etiquetas_anio)) {
    col <- LETTERS[2 + j]
    crit <- sprintf('%s,$A%d,%s,%s$2,%s,"Regular",%s,"<>Verano"', rng("C"), filas, rng("A"), col, rng("F"), rng("B"))
    writeFormula(wb, h, if (contar) sprintf("COUNTIFS(%s)", crit) else sprintf("SUMIFS(%s,%s)", rng("G"), crit),
                 startCol = 2 + j, startRow = 3)
  }
  writeFormula(wb, h, sprintf("SUM(C%d:G%d)", filas, filas), startCol = 8, startRow = 3)
  ult <- 2 + n_cur
  writeData(wb, h, "Total", startRow = ult + 1)
  for (j in 3:8) writeFormula(wb, h, sprintf("SUM(%s3:%s%d)", LETTERS[j], LETTERS[j], ult), startCol = j,
                              startRow = ult + 1)
  formato(h, 2, 8, c(13, 27, 10, 10, 10, 10, 10, 10), ultima_fila = ult + 1, cols_num = 3:8)
  addStyle(wb, h, est_negrita, rows = ult + 1, cols = 1:8, gridExpand = TRUE, stack = TRUE)
}

# ---- Hoja "Tipos de sección"
h <- "Tipos de sección"
addWorksheet(wb, h)
writeData(wb, h, "Registros de cursos MATE del Departamento por tipo de sección (todos los periodos y niveles)",
          startRow = 1)
fila(h, c("Año académico", "Regulares: secciones", "Regulares: matrículas", "Especiales con docente: secciones",
          "Especiales con docente: matrículas", "Especiales sin docente: registros",
          "Especiales sin docente: matrículas", "Total de registros"), 2)
filas <- 2 + seq_along(etiquetas_anio)
writeData(wb, h, etiquetas_anio, startRow = 3, colNames = FALSE)
for (k in seq_along(tipos)) {
  crit <- sprintf('%s,$A%d,%s,"%s"', rng("A"), filas, rng("F"), tipos[k])
  writeFormula(wb, h, sprintf("COUNTIFS(%s)", crit), startCol = 2 * k, startRow = 3)
  writeFormula(wb, h, sprintf("SUMIFS(%s,%s)", rng("G"), crit), startCol = 2 * k + 1, startRow = 3)
}
writeFormula(wb, h, sprintf("B%d+D%d+F%d", filas, filas, filas), startCol = 8, startRow = 3)
writeData(wb, h, "Total", startRow = 8)
for (j in 2:8) writeFormula(wb, h, sprintf("SUM(%s3:%s7)", LETTERS[j], LETTERS[j]), startCol = j, startRow = 8)
writeData(wb, h, paste("Los resúmenes de las demás hojas cuentan solo las secciones regulares. Los registros especiales",
                       "sin docente llevan códigos como 625 y 650 o siglas de otros recintos (ARE, BAY, CAR, PON); su",
                       "significado está pendiente de confirmar."), startRow = 10)
formato(h, 2, 8, c(16, 12, 12, 13, 13, 13, 13, 12), ultima_fila = 8, cols_num = 2:8)
addStyle(wb, h, est_negrita, rows = 8, cols = 1:8, gridExpand = TRUE, stack = TRUE)

# ---- Hoja "Oferta por semestre"
h <- "Oferta por semestre"
addWorksheet(wb, h)
writeData(wb, h, "Secciones regulares de los cursos MATE subgraduados, por curso y semestre", startRow = 1)
fila(h, c("Curso", "Grupo", paste0(semestres$anio, ", ", tolower(semestres$periodo)), "Semestres con oferta",
          "Secciones", "Matrículas", "Matrículas por sección"), 2)
filas <- 2 + seq_len(n_cur)
writeData(wb, h, cursos, startRow = 3, colNames = FALSE)
for (j in seq_len(nrow(semestres))) {
  writeFormula(wb, h, sprintf('COUNTIFS(%s,$A%d,%s,"%s",%s,"%s",%s,"Regular")', rng("C"), filas, rng("A"),
                              semestres$anio[j], rng("B"), semestres$periodo[j], rng("F")),
               startCol = 2 + j, startRow = 3)
}
writeFormula(wb, h, sprintf('COUNTIF(C%d:L%d,">0")', filas, filas), startCol = 13, startRow = 3)
writeFormula(wb, h, sprintf("SUM(C%d:L%d)", filas, filas), startCol = 14, startRow = 3)
writeFormula(wb, h, sprintf('SUMIFS(%s,%s,$A%d,%s,"Regular",%s,"<>Verano")', rng("G"), rng("C"), filas, rng("F"),
                            rng("B")), startCol = 15, startRow = 3)
writeFormula(wb, h, sprintf("O%d/N%d", filas, filas), startCol = 16, startRow = 3)
ult <- 2 + n_cur
writeData(wb, h, "Total", startRow = ult + 1)
for (j in c(3:12, 14:15)) writeFormula(wb, h, sprintf("SUM(%s3:%s%d)", LETTERS[j], LETTERS[j], ult), startCol = j,
                                       startRow = ult + 1)
writeFormula(wb, h, sprintf("O%d/N%d", ult + 1, ult + 1), startCol = 16, startRow = ult + 1)
writeData(wb, h, paste("Cuenta las secciones con código regular del primer y el segundo semestre; no incluye las",
                       "sesiones de verano. Matrículas por sección: matrículas ÷ secciones."), startRow = ult + 3)
writeData(wb, h, paste0("Cursos de concentración del bachillerato según la página del programa (", url_programa,
                        "): MATE 3152, 3325, 3153, 4009, 4031, 4081, 5001, 5002 y 5201, más Seminario I y Seminario ",
                        "II; MATE 3151 es requisito de educación general. En los horarios del Departamento, MATE 3070 ",
                        "es Seminario I y MATE 3170 es Seminario Sub-graduado II."), startRow = ult + 4)
formato(h, 2, 16, c(13, 27, rep(11, 10), 11, 10, 11, 11), ultima_fila = ult + 1, cols_num = 3:15)
addStyle(wb, h, createStyle(numFmt = "0.0"), rows = 3:(ult + 1), cols = 16, gridExpand = TRUE, stack = TRUE)
addStyle(wb, h, est_negrita, rows = ult + 1, cols = 1:16, gridExpand = TRUE, stack = TRUE)

# ---- Hoja "Docentes por semestre"
h <- "Docentes por semestre"
addWorksheet(wb, h)
writeData(wb, h, paste("Docentes identificados en las secciones regulares de cursos MATE, por periodo académico,",
                       "nombramiento y grado académico"), startRow = 1)
fila(h, c("Año académico", "Periodo", "Docentes identificados", "Regular a tiempo completo",
          "Temporero a tiempo completo", "Temporero a tiempo parcial", "Estudiante", "Nombramiento no definido",
          "Con doctorado", "Con maestría", "Grado no definido"), 2)
filas <- 2 + seq_len(n_per)
writeData(wb, h, clave_periodo, startRow = 3, colNames = FALSE)
base <- sprintf("%s,%s,$A%d,%s,$B%d", rng("N"), rng("A"), filas, rng("B"), filas)
writeFormula(wb, h, sprintf("SUMIFS(%s)", base), startCol = 3, startRow = 3)
for (k in seq_along(lista_nombramientos)) {
  writeFormula(wb, h, sprintf('SUMIFS(%s,%s,"%s")', base, rng("P"), lista_nombramientos[k]), startCol = 3 + k,
               startRow = 3)
}
for (k in seq_along(lista_grados)) {
  writeFormula(wb, h, sprintf('SUMIFS(%s,%s,"%s")', base, rng("Q"), lista_grados[k]), startCol = 8 + k, startRow = 3)
}
writeData(wb, h, paste("Cada docente cuenta una vez por periodo, con el nombramiento y el grado de su primera sección",
                       "regular (columnas N, P y Q de la hoja “Secciones”). Incluye las secciones subgraduadas y",
                       "graduadas."), startRow = 2 + n_per + 2)
writeData(wb, h, paste("Nombramiento: campo Instructor Employment Category. Grado académico: campo Instructor Grade;",
                       "“no definido” incluye a los docentes en puestos directivos, cuyo rango académico no figura en",
                       "el conjunto de datos. Véase la hoja “Notas”."), startRow = 2 + n_per + 3)
formato(h, 2, 11, c(14, 17, 13, 13, 13, 13, 12, 14, 12, 12, 12), ultima_fila = 2 + n_per, cols_num = 3:11)

# ---- Hoja "Secciones por nombramiento"
h <- "Secciones por nombramiento"
addWorksheet(wb, h)
writeData(wb, h, paste("Secciones regulares de los cursos MATE subgraduados según el nombramiento y el grado académico",
                       "del docente, por grupo de cursos y año académico (primer y segundo semestre)"), startRow = 1)
fila(h, c("Grupo de cursos", "Año académico", "Regular a tiempo completo", "Temporero a tiempo completo",
          "Temporero a tiempo parcial", "Estudiante", "Nombramiento no definido", sin_docente, "Total de secciones",
          "Docente con doctorado", "Docente con maestría", "Grado no definido"), 2)
n_anios <- length(etiquetas_anio)
cols_valor <- LETTERS[3:12]                            # columnas C a L
for (b in seq_along(grupos)) {
  f0 <- 3 + (n_anios + 1) * (b - 1)                    # primera fila del bloque
  filas <- f0 + seq_len(n_anios) - 1
  writeData(wb, h, data.frame(grupos[b], c(etiquetas_anio, "Total"), stringsAsFactors = FALSE), startRow = f0,
            colNames = FALSE)
  crit <- sprintf('%s,$A%d,%s,$B%d,%s,"Regular",%s,"<>Verano"', rng("E"), filas, rng("A"), filas, rng("F"), rng("B"))
  valores <- c(lista_nombramientos, sin_docente)
  for (k in seq_along(valores)) {
    writeFormula(wb, h, sprintf('COUNTIFS(%s,%s,"%s")', crit, rng("P"), valores[k]), startCol = 2 + k, startRow = f0)
  }
  writeFormula(wb, h, sprintf("SUM(C%d:H%d)", filas, filas), startCol = 9, startRow = f0)
  for (k in seq_along(lista_grados)) {
    writeFormula(wb, h, sprintf('COUNTIFS(%s,%s,"%s")', crit, rng("Q"), lista_grados[k]), startCol = 9 + k,
                 startRow = f0)
  }
  for (j in 3:12) writeFormula(wb, h, sprintf("SUM(%s%d:%s%d)", LETTERS[j], f0, LETTERS[j], f0 + n_anios - 1),
                               startCol = j, startRow = f0 + n_anios)
}
f0 <- 3 + (n_anios + 1) * length(grupos)
filas <- f0 + seq_len(n_anios) - 1
writeData(wb, h, data.frame("Total subgraduado", c(etiquetas_anio, "Total"), stringsAsFactors = FALSE), startRow = f0,
          colNames = FALSE)
for (j in 3:12) {
  writeFormula(wb, h, sprintf("%s%d+%s%d+%s%d", LETTERS[j], 2 + seq_len(n_anios), LETTERS[j], 8 + seq_len(n_anios),
                              LETTERS[j], 14 + seq_len(n_anios)), startCol = j, startRow = f0)
  writeFormula(wb, h, sprintf("SUM(%s%d:%s%d)", LETTERS[j], f0, LETTERS[j], f0 + n_anios - 1), startCol = j,
               startRow = f0 + n_anios)
}
ult_n <- f0 + n_anios
writeData(wb, h, paste("Cuenta secciones, no docentes. Nombramiento y grado académico del docente de cada sección:",
                       "columnas P y Q de la hoja “Secciones”. Las columnas C a H suman el total de secciones; las",
                       "columnas J a L, más la H, también."), startRow = ult_n + 2)
formato(h, 2, 12, c(27, 14, 13, 13, 13, 12, 14, 14, 12, 13, 13, 12), ultima_fila = ult_n, cols_num = 3:12)
addStyle(wb, h, est_negrita, rows = seq(8, ult_n, by = n_anios + 1), cols = 1:12, gridExpand = TRUE, stack = TRUE)

# ---- Hoja "Secciones": un registro por fila
h <- "Secciones"
addWorksheet(wb, h)
tabla <- secciones[, c("anio", "periodo", "curso", "seccion", "grupo", "tipo", "estudiantes", "bajas", "nivel",
                       "actividad", "docente", "sesion", "archivo")]
names(tabla) <- c("Año académico", "Periodo", "Curso", "Sección", "Grupo", "Tipo de sección", "Estudiantes", "Bajas",
                  "Nivel", "Actividad", "Docente (clave)", "Sesión en el archivo", "Archivo")
writeData(wb, h, tabla, startRow = 1)
fila(h, c("Docente nuevo en el periodo", "Docente nuevo en el periodo (subgraduado)"), 1, col = 14)
i <- 2:ultima
writeFormula(wb, h, sprintf(paste0('IF(AND(F%d="Regular",K%d<>"No identificado"),IF(COUNTIFS($A$2:A%d,A%d,$B$2:B%d,B%d,',
                                   '$F$2:F%d,"Regular",$K$2:K%d,K%d)=1,1,0),0)'), i, i, i, i, i, i, i, i, i),
             startCol = 14, startRow = 2)
writeFormula(wb, h, sprintf(paste0('IF(AND(F%d="Regular",K%d<>"No identificado",I%d="Subgraduado"),IF(COUNTIFS($A$2:A%d,A%d,',
                                   '$B$2:B%d,B%d,$F$2:F%d,"Regular",$I$2:I%d,"Subgraduado",$K$2:K%d,K%d)=1,1,0),0)'),
                            i, i, i, i, i, i, i, i, i, i, i), startCol = 15, startRow = 2)
tabla_docente <- secciones[, c("nombramiento", "grado_docente")]
names(tabla_docente) <- c("Nombramiento del docente", "Grado académico del docente")
writeData(wb, h, tabla_docente, startCol = 16, startRow = 1)
formato(h, 1, 17, c(13, 17, 11, 9, 26, 21, 12, 8, 13, 24, 16, 30, 22, 14, 16, 26, 24), titulo = FALSE)
addStyle(wb, h, est_texto, rows = i, cols = 4, gridExpand = TRUE, stack = TRUE)
freezePane(wb, h, firstRow = TRUE)

# ---- Hoja "Notas"
h <- "Notas"
addWorksheet(wb, h)
notas <- c(
  "Notas metodológicas",
  paste0("Fuente. Administración Central de la Universidad de Puerto Rico, tablero “Secciones de Cursos”, pestaña ",
         "“Dataset”: archivos del Recinto Universitario de Río Piedras “Cursos_2021-2022.csv” a “Cursos_2025-2026.csv”, ",
         "descargados el 30 de noviembre de 2026. Tablero: ", url_tablero),
  paste0("Alcance. Registros con el campo Department igual a “Matematicas” y código de curso MATE (", n_reg,
         " registros). La fila “Matematicas” del tablero incluye además los cursos CCOM, de Ciencia de Cómputos, que ",
         "aquí se excluyen. Tampoco se incluyen los cursos MATE registrados bajo otros departamentos (“Articulacion ",
         "Universitaria”, “Division De Educ Continuada Y Ext” y “Escuela Superior”)."),
  paste0("Unidad. Cada fila de la hoja “Secciones” es un registro del conjunto de datos: una sección de un curso en ",
         "un periodo académico. El conjunto de datos no contiene secciones sin estudiantes."),
  paste0("Tipo de sección. “Regular”: código de tres caracteres que empieza por 0 (001 a 015, 023, 033 y 0U1). ",
         "“Especial con docente”: otro código, con docente identificado. “Especial sin docente”: otro código, sin ",
         "docente identificado: el campo Instructor Id dice “Not Defined” o lleva un identificador genérico, que es el ",
         "que figura en secciones de más de 10 departamentos del mismo archivo (ocurre en 2025-26). Los resúmenes ",
         "cuentan solo las secciones regulares; la hoja “Tipos de sección” muestra las demás."),
  paste0("Grupos. Educación general: MATE 3105, 3018, 3019, 3036, 3041 y 3042. Servicio a otros programas: MATE 3001, ",
         "3171, 3172, 3026, 3151, 3152 y 3163. Propias del bachillerato: los demás cursos MATE de nivel subgraduado. ",
         "Graduado: cursos de nivel graduado."),
  paste0("Matrículas. Campo Students del conjunto de datos: inscripciones por sección, no personas distintas. Incluye ",
         "a quienes luego se dieron de baja; las bajas (campo Withdraws) figuran en la columna “Bajas”. En ningún ",
         "registro de los archivos las bajas superan a los estudiantes."),
  paste0("Año académico. Los resúmenes por año suman el primer y el segundo semestre. Las sesiones de verano se ",
         "informan aparte en la hoja “Por semestre”; el archivo de 2021-2022 no contiene sesión de verano."),
  paste0("Docentes. La columna “Docente (clave)” sustituye el identificador del conjunto de datos por una clave ",
         "anónima. “No identificado” indica que el conjunto de datos no identifica al docente de esa sección. Las ",
         "columnas N y O de la hoja “Secciones” valen 1 en la primera sección regular de cada docente en el periodo, ",
         "de modo que su suma cuenta docentes distintos."),
  paste0("Comprobación con el tablero. El archivo de 2025-2026 reproduce las cifras del tablero para la fila ",
         "“Matematicas”: 120 secciones y 2,133 matrículas en el primer semestre, y 126 y 1,729 en el segundo. ",
         "Desglose: primer semestre, 66 secciones MATE subgraduadas (58 regulares y 8 especiales), 18 MATE graduadas ",
         "y 36 CCOM; segundo semestre, 72 (55 regulares y 17 especiales), 16 y 38."),
  paste0("Comprobación con los horarios del Departamento. Segundo semestre de 2025-26: las 55 secciones regulares ",
         "subgraduadas coinciden curso por curso con el horario, que lista 56; la sección 0U1 de MATE 3018 no figura ",
         "en el conjunto de datos (", url_horario_c52, "). Primer semestre de 2024-25: 57 secciones regulares frente a ",
         "59 listadas; las secciones 001 de MATE 3171 y 002 de MATE 3026 no figuran en el conjunto de datos (",
         url_horario_c41, ")."),
  paste0("Pendiente. Confirmar el significado de los códigos de sección especiales (150, 190, 300, 625, 650, 901, 2U1 ",
         "y siglas de recintos, entre otros)."),
  paste0("Nombramiento y grado académico del docente. Columnas P y Q de la hoja “Secciones”. Nombramiento: campo ",
         "Instructor Employment Category del conjunto de datos: “Fulltime-Regular” (regular a tiempo completo), ",
         "“Fulltime-Temporary” (temporero a tiempo completo), “Parttime-Temporary” (temporero a tiempo parcial), ",
         "“Estudiante Semestre” y “Estudiante Verano” (estudiante); los demás valores figuran como “No definido”. ",
         "Grado académico: último componente del campo Instructor Grade (“DOCTORADO” o “MAESTRIA”); “No definido” en ",
         "los demás casos, entre ellos los docentes en puestos directivos, cuyo rango académico no figura en el ",
         "conjunto de datos. Las secciones sin docente identificado llevan “Sin docente identificado” en ambas ",
         "columnas."),
  paste0("Docentes y secciones por nombramiento. En la hoja “Docentes por semestre” cada docente cuenta una vez por ",
         "periodo, con los datos de su primera sección regular; en ningún periodo un mismo docente figura con más de ",
         "un nombramiento o grado. La hoja “Secciones por nombramiento” cuenta secciones, no docentes."),
  paste0("Oferta por semestre. La hoja “Oferta por semestre” cuenta las secciones regulares de cada curso ",
         "subgraduado en cada uno de los diez semestres de 2021-22 a 2025-26; no incluye las sesiones de verano.")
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
control <- c(registros = 931, secciones = 566, matriculas = 13132, educacion_general = 76, servicio = 402,
             propias = 88, regular_tiempo_completo = 213, temporeros = 288, propias_regular = 68)
obtenido <- c(registros = n_reg, secciones = sum(anio_secciones), matriculas = sum(anio_matriculas),
              educacion_general = sum(anio_secciones[, grupos[1]]), servicio = sum(anio_secciones[, grupos[2]]),
              propias = sum(anio_secciones[, grupos[3]]),
              regular_tiempo_completo = sum(grupo_nombramiento[, lista_nombramientos[1]]),
              temporeros = sum(grupo_nombramiento[, lista_nombramientos[2:3]]),
              propias_regular = grupo_nombramiento[grupos[3], lista_nombramientos[1]])
if (all(obtenido == control)) {
  cat("Las cifras de control coinciden con las del 30 de noviembre de 2026.\n")
} else {
  warning("Las cifras de control difieren de las del 30 de noviembre de 2026: ",
          paste(names(obtenido), obtenido, collapse = "; "))
}
