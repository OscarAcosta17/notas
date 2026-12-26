# NotasApp - Gestión Universitaria

Aplicación multiplataforma (**Android** y **Windows PC**), *local-first* y sin servidores intermedios, diseñada para que estudiantes universitarios gestionen sus ramos, simulen calificaciones, organicen su horario y agenda, sincronicen su progreso en la nube y descarguen material directamente desde **Aula USM** hacia **Obsidian**. Construida con **Flutter**, **Riverpod 3.x** y **SQLite** (`sqflite` / `sqflite_common_ffi`).

---

## 📥 Descargar APK / Instaladores (Versiones)

Encuentra a continuación el historial de versiones de la aplicación y sus instaladores oficiales para **Android (.apk)** y **Windows PC (.exe instalador / .zip portable)**.

### [v1.5.0] - Aviso de Cambios en Drive, Seguridad Reforzada, Firma Privada y Mantenimiento
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.5.0.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.5.0/NotasApp-v1.5.0.apk) · [NotasApp-Setup-v1.5.0.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.5.0/NotasApp-Setup-v1.5.0.exe) · [NotasApp-Windows-v1.5.0.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.5.0/NotasApp-Windows-v1.5.0.zip)

> **Importante para usuarios de Android:** A partir de **`v1.5.0`**, los lanzamientos oficiales de Android se firman con una clave de publicación propia. Si vienes de `v1.4.4` o anterior, **guarda una copia** (Google Drive o `.json`), desinstala la versión anterior una única vez e instala `NotasApp-v1.5.0.apk`. Desde `v1.5.0` en adelante todas las actualizaciones volverán a instalarse directo encima. *(En Windows no hace falta desinstalar: actualiza normal desde la app.)*

#### ✨ Novedades y Mejoras:
* **🔔 Mini Alerta de Cambios en Google Drive al Abrir:**
  * Si editaste tus ramos o notas en otro dispositivo, al abrir **NotasApp** verás un banner compacto arriba avisándote la fecha y carpeta del cambio, con botones **Actualizar** o **Descartar**.
  * Funciona de manera silenciosa: si no tienes conexión o no hay cambios nuevos, no molesta ni interrumpe tu trabajo.
* **🔐 Mayor Protección de Credenciales y Lanzamientos:**
  * Los lanzamientos oficiales de Android pasan a usar firma privada propia.
  * Almacenamiento estricto en Android KeyStore y Windows DPAPI (no guarda credenciales en texto plano si falla el cifrado del sistema).
  * Limpieza ampliada de datos sensibles en reportes de error y rotación automática del log del actualizador de Windows.
* **📦 Mantenimiento de Dependencias y Estabilidad:**
  * Actualización segura de las librerías base del proyecto (`http`, `crypto`, `shared_preferences`, `flutter_local_notifications`, `home_widget`, `file_picker`, `url_launcher`, `math_expressions`, `html`, `timezone`).
* **🧪 Pruebas Instrumentadas en Android y CI Continuo:**
  * Nueva suite de pruebas end-to-end en emulador Android (flujo académico + cifrado real del dispositivo) y verificación automática en Linux y Windows en cada cambio a `main`.
* **ℹ️ Acerca de y Privacidad Actualizados:**
  * Se actualizó el diálogo de **Novedades** y la **Política de Privacidad** dentro de la app.

---

### [v1.4.4] - Ícono Material You Predeterminado y Cambio Real de Ícono en Windows
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.4.4.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.4.4/NotasApp-v1.4.4.apk) · [NotasApp-Setup-v1.4.4.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.4.4/NotasApp-Setup-v1.4.4.exe) · [NotasApp-Windows-v1.4.4.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.4.4/NotasApp-Windows-v1.4.4.zip)

#### ✨ Novedades y Mejoras:
* **🎨 Nuevo Ícono Predeterminado (Material You — Dúotono Tonal):**
  * **Material You** ahora es el ícono oficial por defecto en Android, Windows, el instalador y la barra lateral de escritorio.
* **🖥️ Cambio de Ícono Real en Windows:**
  * Al elegir cualquiera de los 6 íconos en **Apariencia → Ícono de la App (Windows)**, ahora se actualiza tanto la ventana y barra de tareas en vivo como tus accesos directos del **Escritorio**, **Menú Inicio** y barra anclada.
* **🔄 Confirmación de Actualización Automática sin Errores:**
  * Junto con la corrección de reinicio introducida en `v1.4.3`, al actualizar de `1.4.3` a `1.4.4` la app se instala en segundo plano y se vuelve a abrir sola sin ningún aviso de error.

---

### [v1.4.3] - Google Drive Listo en 1 Clic y Reinicio Automático en Windows
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.4.3.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.4.3/NotasApp-v1.4.3.apk) · [NotasApp-Setup-v1.4.3.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.4.3/NotasApp-Setup-v1.4.3.exe) · [NotasApp-Windows-v1.4.3.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.4.3/NotasApp-Windows-v1.4.3.zip)

#### ✨ Novedades y Mejoras:
* **☁️ Inicio de Sesión con Google Drive Integrado (Windows y Android):**
  * Ya no se requiere configuración manual: pulsa **Conectar con Google**, elige tu cuenta y selecciona el nombre de tu carpeta en Google Drive (por defecto `NotasApp`) para sincronizar tus Ramos, **Respaldos** y archivos de **Aula USM** entre PC y Android.
* **🔄 Reinicio Automático Reparado en Actualizaciones de Windows:**
  * Corrección en el paso final del actualizador de Windows para que, tras instalar la nueva versión en segundo plano, **NotasApp** se vuelva a abrir automáticamente sin mostrar errores.

---

### [v1.4.2] - Actualizador de Windows Reparado y Conexión Simple con Google Drive
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.4.2.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.4.2/NotasApp-v1.4.2.apk) · [NotasApp-Setup-v1.4.2.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.4.2/NotasApp-Setup-v1.4.2.exe) · [NotasApp-Windows-v1.4.2.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.4.2/NotasApp-Windows-v1.4.2.zip)

#### ✨ Novedades y Mejoras:
* **🔄 Actualización Automática de Windows 100% Reparada:**
  * Ahora, al pulsar **Instalar y Reiniciar** en Windows, el instalador se ejecuta en segundo plano de forma confiable tras cerrar la app, actualiza tu instalación y vuelve a abrir **NotasApp** automáticamente.
* **☁️ Conexión con Google Drive Simple y Sin Configuraciones Técnicas:**
  * Eliminados los campos técnicos de configuración manual: ahora solo ves **Conectar con Google** para elegir tu cuenta y un campo para elegir el **nombre de tu carpeta en Google Drive** (por defecto `NotasApp`).
  * Desde **Cuenta y Carpeta** puedes renombrar tu carpeta, cambiar de cuenta o desconectarla en cualquier momento, compartiendo Ramos, **Respaldos** y **Aula USM** entre Android y PC.
  * Sección de **Respaldo local y mantenimiento** más ordenada y directa.

---

### [v1.4.1] - Android 17 Más Limpio, Configuración PC Nativa con Ícono Editable y Google Drive Unificado
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.4.1.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.4.1/NotasApp-v1.4.1.apk) · [NotasApp-Setup-v1.4.1.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.4.1/NotasApp-Setup-v1.4.1.exe) · [NotasApp-Windows-v1.4.1.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.4.1/NotasApp-Windows-v1.4.1.zip)

#### ✨ Novedades y Mejoras:
* **🎨 Mayor Coherencia Visual en Android 17:**
  * Botones, chips, selectores segmentados y campos de búsqueda refinados con bordes más sutiles, forma de cápsula limpia y eliminación de dobles marcos en la barra inferior y controles de **Ramos**.
* **🖥️ Configuraciones Pensadas para PC:**
  * En Windows se ocultan las opciones exclusivas de Android (Material You, barra inferior móvil, gestos de deslizamiento, háptica y sonidos móviles) y se eliminan encabezados duplicados en el panel derecho.
  * **Apariencia** y **Datos y Almacenamiento** mucho más simples: lo esencial queda al frente y los ajustes avanzados pasan a un panel desplegable.
* **✨ Nuevo Ícono de Windows Nítido y Editable en Vivo:**
  * Reemplazado el ícono de escritorio por un diseño de alta resolución con esquinas redondeadas y soporte para cambiar entre los **6 íconos** directamente en la ventana y barra de tareas.
* **☁️ Google Drive Unificado en 3 Botones:**
  * Una sola sección para conectar tu cuenta (compatible con **Google Cloud Console** y acceso rápido por token), sincronizar tus **Ramos**, guardar **copias de seguridad fechadas** y respaldar tus archivos de **Aula USM** en la carpeta `NotasApp/`.
* **🔄 Actualizaciones Más Confiables en Android y Windows:**
  * Instalador nativo mejorado para Android y corrección del acento en la barra de título de Windows (`Gestión Universitaria`).

---

### [v1.4.0] - Escritorio Windows Glass, Android Más Limpio y Actualizador Windows Reparado
**Fecha**: Diciembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.4.0.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/NotasApp-v1.4.0.apk) · [NotasApp-Setup-v1.4.0.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/NotasApp-Setup-v1.4.0.exe) · [NotasApp-Windows-v1.4.0.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.4.0/NotasApp-Windows-v1.4.0.zip)

#### ✨ Novedades y Mejoras:
* **🖥️ Nuevo Diseño de Escritorio Glass para Windows:**
  * Interfaz pensada para pantallas de escritorio con **barra superior compacta** (navegación Atrás/Adelante, buscador `Ctrl+K`, estado de sincronización y cambio rápido de tema), **barra lateral fija** con acceso directo a tus ramos del semestre, **cabecera atmosférica** adaptada al color del curso y **barra de estado inferior** con tu próxima evaluación.
  * **Horario Semanal Completo (Lunes a Viernes × bloques USM)** con creación y edición directa desde cada celda, además de **Agenda**, **Aula USM** y **Configuración** en vista dividida de 2 paneles.
  * **Atajos de teclado:** `Ctrl+1..5` para cambiar de sección, `Ctrl+N` para crear ramo o bloque, `Ctrl+K`/`Ctrl+F` para buscar y `Esc` para volver.
  * **Ventana nativa Windows 11:** apertura centrada con dimensiones cómodas, esquinas redondeadas y barra de título sincronizada con el modo claro/oscuro.
* **📱 Android Más Limpio y Coherente:**
  * Nueva barra de búsqueda en píldora en **Ramos** con accesos rápidos para alternar vista lista/cuadrícula y densidad compacta, contador de ramos en la cabecera y mayor armonía visual entre **Ramos**, **Detalle**, **Horario**, **Agenda** y **Aula USM**.
* **🔄 Sistema de Actualizaciones de Windows Rehecho:**
  * Detecta automáticamente si usas la versión **instalable (`.exe`)** o **portable (`.zip`)** y descarga el paquete correspondiente desde GitHub Releases.
  * Instalación más confiable con soporte para rutas con espacios o acentos, espera de liberación de archivos en uso, reintentos automáticos en modo portable, registro de diagnóstico y apertura asistida si se requiere intervención manual.
* **⚡ Arranque y Fluidez Mejorados:**
  * Carga inicial más rápida al diferir tareas secundarias después del primer cuadro, eliminación de recargas innecesarias al cambiar de pestaña y mejor aislamiento de renderizado.

---

### [v1.3.2] - Optimización General, Precisión Matemática y Mejoras de Estabilidad
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.3.2.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.3.2/NotasApp-v1.3.2.apk) · [NotasApp-Setup-v1.3.2.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.3.2/NotasApp-Setup-v1.3.2.exe) · [NotasApp-Windows-v1.3.2.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.3.2/NotasApp-Windows-v1.3.2.zip)

#### ✨ Novedades y Mejoras:
* **🧮 Precisión en el Motor Matemático y Editor de Fórmulas:**
  * Soporte ampliado en fórmulas personalizadas para funciones `min(...)` y `max(...)` con múltiples argumentos anidados, validación en vivo antes de guardar y manejo mejorado de variables posicionales (`e1`, `e2`, ...).
  * Cálculo refinado en promedios geométricos (incluyendo evaluaciones calificadas con `0.0`) y distribución automática del peso restante cuando coexisten evaluaciones con y sin ponderación explícita.
* **🏛️ Estabilidad y Rendimiento en Aula USM:**
  * Descarga de archivos optimizada por *streaming* directo a disco para reducir el uso de memoria en documentos pesados, selección por sección con estado intermedio y opción para desvincular manualmente un curso de su Ramo asociado.
  * Mejoras de fluidez al filtrar recursos, exportar índices Markdown para Obsidian y sincronizar entregas con la Agenda.
* **📅 Horario, Agenda, Widgets y Almacenamiento:**
  * Consultas SQLite optimizadas para carga rápida de la Agenda, persistencia del semestre activo en widgets nativos y reordenamiento fluido de asignaturas tanto en Lista como en Cuadrícula.
  * Exportación de calendarios `.ics` mejorada conforme al estándar iCalendar, reprogramación automática de recordatorios al ajustar tiempos de anticipación y gestión de archivos temporales en una carpeta de caché dedicada.
* **🛡️ Confiabilidad y Protección de Datos:**
  * Protección mejorada de sesiones locales en el dispositivo, validación de integridad al importar copias de seguridad SQLite (`.db`) con recuperación automática ante archivos inválidos y limpieza automática de datos sensibles al generar diagnósticos de error.

---

### [v1.3.1] - Port Completo y Fiel de Aula-Scrapt + Indicador Vivo de Google Drive
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.3.1.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.3.1/NotasApp-v1.3.1.apk) · [NotasApp-Setup-v1.3.1.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.3.1/NotasApp-Setup-v1.3.1.exe) · [NotasApp-Windows-v1.3.1.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.3.1/NotasApp-Windows-v1.3.1.zip)

#### ✨ Novedades y Mejoras:
* **🏛️ Port 100% Fiel de `Aula-Scrapt USM` dentro de NotasApp:**
  * **Scraper Completo de Moodle:** Rastrea automáticamente cursos de pestañas múltiples (`onetopic` / `Tiles`), aplana recursivamente carpetas internas `/mod/folder/` conservando la jerarquía de subcarpetas, extrae adjuntos `pluginfile.php` incrustados en resúmenes/actividades, sigue redirecciones HTTP con actualización de cookies y desenrolla wrappers HTML (`resourceworkaround`).
  * **Explorador de Destino y Grafos Obsidian `.md`:** Selector interactivo de carpetas (`Obsidian`, `Documents/Aula-USM`, `Download/Aula-USM`, selector del sistema o carpeta interna), historial y deduplicación por SHA-256 (`.aula-scrapt-index.json`), más generación automática de notas `00 - Indice Aula - <Ramo>.md` y `00 - Seccion - <Sección>.md` con `[[wikilinks]]`, checkboxes y callouts de entregas.
  * **UI Fiel de Aula-Scrapt + Sinergia NotasApp:** Diseño expresivo con `assets/aula_logo.png`, barra de búsqueda, filtros (`Archivos`, `Pendientes`, `Entregas`, `Todo`), Radar de entregas próximas, notificaciones de archivos nuevos, vista adaptativa de 2 paneles en escritorio y sincronización directa con Ramos y Agenda de NotasApp.
* **☁️ Google Drive Sync con Indicador de Estado y Renovación por Token Expirado:**
  * Nuevo indicador en vivo (`Sincronizado`, `Sincronizando...`, `Token expirado`, `Error`) tanto en la barra superior de **Inicio** como en **Ajustes ➔ Datos y Respaldo**.
  * Detección automática de Refresh Tokens revocados/expirados (`HTTP 400/401/403` / `invalid_grant`) con alerta persistente y botón de renovación en 1 toque hacia `ogd.richardxiong.com`.

---

### [v1.3.0] - Pestaña Integrada Aula USM, Sinergia Académica e Instalador Windows Auto-Actualizable
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.3.0.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.3.0/NotasApp-v1.3.0.apk) · [NotasApp-Setup-v1.3.0.exe](https://github.com/OscarAcosta17/notas/releases/download/v1.3.0/NotasApp-Setup-v1.3.0.exe) · [NotasApp-Windows-v1.3.0.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.3.0/NotasApp-Windows-v1.3.0.zip)

#### ✨ Novedades y Mejoras:
* **🏛️ Nueva Pestaña Integrada de Aula USM (Sinergia Total con NotasApp):** Incorpora el ecosistema de `Aula-Scrapt` directamente como cuarta pestaña (`Ramos` ➔ `Horario` ➔ `Agenda` ➔ `Aula`) manteniendo la estética Android 17 / Material 3 Expressive:
  * **Multi-Acceso Seguro:** WebView USM integrado en Android (`CookieManager` nativo + `moodlemobile://`), autenticación con `Token WebService` / cookie `MoodleSession`, vinculación por **PIN** desde `Aula-Scrapt PC`, y detección/importación automática de `session.json` y `settings.json` locales en Windows.
  * **Sinergia Directa con Ramos y Agenda:** Empareja cursos de Aula con tus ramos activos (heredando color, estilo visual y promedio), crea ramos faltantes en 1 clic, envía tareas/cuestionarios con fecha límite directo a la **Agenda** (con categoría `Aula USM` al `0%` para no alterar ponderaciones y recordatorios automáticos) y exporta grafos Markdown con `[[wikilinks]]` para Obsidian.
  * **Descarga Inteligente Multi-Curso:** Organización por curso o sección, detección de descargas previas en disco (`.aula-scrapt-index.json`), filtros por tipo/extensión y barra flotante de descarga en lote.
* **🪟 Instalador Oficial para Windows (`NotasApp-Setup.exe`) y Auto-Update 100% Automático:**
  * Instalador nativo con Inno Setup 6 (instalación por usuario en `%LOCALAPPDATA%\Programs\NotasApp`, icono Cristal A+, accesos directos en Menú Inicio y Escritorio).
  * `UpdaterService` ahora prioriza `.exe` sobre `.zip` en Windows, instala silenciosamente (`/VERYSILENT /CLOSEAPPLICATIONS`) o reemplaza archivos del `.zip` en segundo plano sin bloquear el ejecutable y reinicia `NotasApp` automáticamente.
* **☁️ Cloud Sync Ampliado:** Respalda y sincroniza también tokens/cookies de Aula, mapeos de carpetas, subcarpetas y vínculos curso–ramo entre Android y PC.

---

### [v1.2.4] - Google Drive Sync (Estilo Obsidian) y 4 Nuevos Iconos Android 17
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.2.4.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.2.4/NotasApp-v1.2.4.apk) · [NotasApp-Windows-v1.2.4.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.2.4/NotasApp-Windows-v1.2.4.zip)

#### ✨ Novedades y Mejoras:
* **🟢 Sincronización Directa con Google Drive (Estilo `Obsidian-Google-Drive`, sin configurar Google Cloud):** Conecta tu cuenta en **Ajustes ➔ Datos y Respaldo ➔ Google Drive Sync**, inicia sesión en `ogd.richardxiong.com`, pega tu Refresh Token y sincroniza (`Subir ahora` / `Descargar` / auto-sync) tu paquete `notas_sync_bundle.json` directamente en la carpeta **`NotasApp`** de tu Google Drive mediante Drive API v3 tanto en Android como en Windows PC.
* **🎨 4 Nuevos Iconos Estilo Android 17 (6 Opciones en Total):** Amplía **Ajustes ➔ Apariencia ➔ Icono de la App** con 4 propuestas funcionales y seleccionables en vivo para el launcher de Android y vista "Acerca de":
  * **Cristal A+**, **Cápsulas M3**, **Libreta Glass** y **Material You Dúotono**, junto a **Clásico** y **Minimalista**.
* **💻 Incluye todas las funciones de v1.2.3:** App nativa para Windows PC, GitHub Secret Gist, Carpeta Sincronizada, paquete portable `.json`, Sistema de Reporte de Fallos con Tickets en GitHub Issues y Auto-Updater Multiplataforma.

---

### [v1.2.3] - App de Escritorio Windows, Reporte de Fallos y Sincronización Local/Gist
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.2.3.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.2.3/NotasApp-v1.2.3.apk) · [NotasApp-Windows-v1.2.3.zip](https://github.com/OscarAcosta17/notas/releases/download/v1.2.3/NotasApp-Windows-v1.2.3.zip)

#### ✨ Novedades y Mejoras:
* **💻 App de Escritorio Nativa para Windows PC:** NotasApp ahora corre nativamente en Windows con SQLite de escritorio (`sqflite_common_ffi`), título de ventana dedicado, arrastre fluido con mouse/trackpad, resguardo seguro en servicios exclusivos de Android y publicación automática de paquete `.zip` junto al `.apk`.
* **☁️ Base de Sincronización Multiplataforma (`CloudSyncService`):** Empaqueta toda tu base académica (`semesters`, `subjects`, `categories`, `evaluations`, `horario_clases`) y tus ajustes visuales/escala en un paquete portable `notas_sync_bundle.json`.
  * **🔐 Nube Privada con GitHub Gist Secreto y Carpeta Local:** Respalda en GitHub Gist privado, vincula carpetas de Google Drive Desktop / OneDrive y activa auto-sincronización al editar datos.
  * **📦 Paquete Portable `.json` e Importación Universal:** Exporta o importa tanto paquetes `.json` multiplataforma como bases SQLite `.db` tradicionales desde cualquier dispositivo.
* **🐛 Sistema de Reporte de Fallos y Tickets en GitHub Issues:** Captura automática de errores y stack traces en segundo plano tanto en Android como en Windows, con formulario integrado para abrir tickets pre-rellenados o enviarlos directamente a GitHub con ficha técnica.
* **🔄 Auto-Updater Multiplataforma:** Detecta automáticamente `.apk` en Android o `.zip` en Windows dentro de GitHub Releases.

---

### [v1.2.2] - 5 Diseños de Navegación, Degradados en Ramos y Selector Visual de Icono
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.2.2.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.2.2/NotasApp-v1.2.2.apk)

**Novedades y Características:**
- **5 Diseños de Barra de Navegación:** Conserva *Flotante + FAB* y *Dock clásico*, y suma **Google M3 Expressive** (cápsula compacta centrada donde la pestaña activa se expande horizontalmente), **One UI 7** (cápsula elevada con píldora sólida de alto contraste y FAB circular) y **Cápsula Cristal** (con indicador luminoso inferior), todos con vista previa en vivo en Apariencia.
- **Nuevos Estilos de Color en Ramos (8 modos):** Incorpora **Degradado Izq ➔ Der** (que nace desde el borde izquierdo y se desvanece suavemente hacia la derecha), **Resplandor Lateral** (aura radial desde el centro izquierdo), **Neón / Doble Acento** y **Banda Superior**, además de *Mixto*, *Franja*, *Tinte* y *Borde*.
- **Selector de Icono de la App Funcional y con Vista Previa:** Corrige el cambio de ícono en Android implementando un `MethodChannel` nativo directo sobre `PackageManager.setComponentEnabledSetting` (`MainActivityAlias` / `Icon2`), acompañado de tarjetas visuales lado a lado mostrando `assets/icon.jpg` (*Clásico*) y `assets/icon2.png` (*Minimalista*).

---

### [v1.2.1] - Navegación Expressive, Color Terciario Real y Apariencia Ampliada
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.2.1.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.2.1/NotasApp-v1.2.1.apk)

**Novedades y Características:**
- **Nueva Navegación Flotante Android 17:** Reemplaza la antigua burbuja dividida por una **Floating Toolbar** translúcida con indicador tonal deslizante y botón `+` lateral acoplado (`Flotante + FAB`, predeterminado), además de conservar el modo clásico **Dock** configurable en Apariencia.
- **Deslizamiento Horizontal Continuo (`PageView`):** Cambia suavemente entre **Ramos**, **Horario** (auto-enfocado al día actual) y **Agenda** deslizando horizontalmente sin interferir con los días de clase.
- **Selector de Semestre en Cabecera:** Píldora interactiva en la barra superior (`Semestre ⌄`) para cambiar, crear, renombrar o eliminar períodos liberando espacio útil, manteniendo el modo clásico de **Chips** como alternativa.
- **Color Destacado (Terciario) Real:** Propaga globalmente `accentColor` y `accentContainer` en `NotasVisualTokens` hacia interruptores, controles deslizantes, indicadores, insignia tonal, pestañas y FAB; corrige cancelación del selector cromático y desactiva Material You automáticamente al fijar un acento manual.
- **Apariencia Ampliada (`Ajustes ➔ Apariencia`):** Añade selector de contraste **OLED puro (`#000000`)**, etiquetas de navegación (**Siempre / Activa / Íconos**), radio de tarjetas (**Compacto / Medio / Expresivo**), estilo de color por asignatura (**Mixto / Franja / Tinte / Borde**), vibración háptica y vistas previas en vivo.
- **Progreso de Evaluación en Ramos:** Barra e insignia sutil `% evaluado` en la tarjeta principal de `RamoDetailView`.
- **Actualizador OTA Mejorado y Firma Unificada:** Nueva pantalla completa `UpdateScreen` al detectar actualización al inicio o desde Ajustes, descargas pausables y reanudables (`Range` / `.apk.part`), verificación de permiso `REQUEST_INSTALL_PACKAGES` + MIME APK explícito y keystore consistente para instalar directamente sobre versiones anteriores.

---

### [v1.2.0] - Rediseño Android 17 (Material 3 Expressive, Efecto Cristal y Material You)
**Fecha**: Noviembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.2.0.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.2.0/NotasApp-v1.2.0.apk)

**Novedades y Características:**
- **Estética Android 17 (Material 3 Expressive):** Interfaz renovada con jerarquía tonal de superficies, tipografía con cifras tabulares en promedios, pestañas en píldora, navegación *edge-to-edge* y transiciones predictivas al retroceder.
- **Efecto Cristal Configurable:** Nueva burbuja de navegación inferior y barras superiores translúcidas con desenfoque (`BackdropFilter`). Elige en **Ajustes ➔ Apariencia** entre 3 niveles (*Sólido*, *Sutil* e *Intenso*).
- **Material You Opcional:** Nuevo interruptor **Colores del sistema (Material You)** para adaptar la paleta de la app a tu fondo de pantalla en Android mediante `dynamic_color`, conservando el diseño monocromático de alto contraste como opción predeterminada.
- **Diálogos y Ajustes Agrupados:** Submenús de configuración organizados en tarjetas agrupadas con previsualización en vivo de cuadrícula y cristal, además de hojas modales y diálogos actualizados sin alterar las reglas ni el motor de notas.

### [v1.1.9] - Fórmulas Avanzadas, Rediseño Visual y Funciones Matemáticas
**Fecha**: Septiembre 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.9.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.9/NotasApp-v1.1.9.apk)

**Novedades y Características:**
- **Calculadora de Fórmulas:** Un editor visual interactivo e inmersivo estilo Photomath para crear fórmulas de evaluación personalizadas mediante botones rápidos.
- **Funciones Matemáticas:** Soporte completo en la calculadora para calcular de forma dinámica promedios usando `min(a,b)`, `max(a,b)`, raíz cuadrada y potencias.
- **Rediseño de Asignaturas:** Las tarjetas de ramos en la pantalla principal han sido re-diseñadas para verse mucho más modernas, utilizando una gruesa y elegante franja de color en el lateral izquierdo que reacciona de acuerdo al color del ramo que hayas configurado.

### [v1.1.8] - Fórmulas Interactivas, Mejoras Visuales y Modo Compacto
**Fecha**: Agosto 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.8.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.8/NotasApp-v1.1.8.apk)

**Novedades y Características:**
- **Fórmulas Interactivas:** Interfaz renovada al crear fórmulas personalizadas. Ahora puedes seleccionar cuántas evaluaciones generar y se crearán variables interactuables (e1, e2...) que podrás tocar para insertar rápidamente en la fórmula como en Excel.
- **Modo Compacto Mejorado:** El modo compacto de visualización de ramos ahora aplica de manera universal y funciona también al utilizar la vista de cuadrícula.
- **Previsualización de Cuadrícula:** Añadido un componente visual en los ajustes para ver cómo se estructurarán las columnas al cambiar entre 2 y 3.
- **Color Terciario Aplicado:** Se corrigió un detalle visual que impedía ver el Color Terciario en botones flotantes y otros elementos de la interfaz.

### [v1.1.7] - Fórmulas Personalizadas, Eliminar Peor Nota y Colores
**Fecha**: Agosto 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.7.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.7/NotasApp-v1.1.7.apk)

**Novedades y Características:**
- **Tipos de Promedios y Fórmulas:** Calcula el promedio de una categoría usando Promedio Aritmético, Promedio Geométrico o creando tu propia Fórmula Personalizada.
- **Eliminar Peor Nota:** Opción en las categorías para ignorar automáticamente la calificación más baja al calcular el promedio.
- **Colores para Asignaturas:** Personaliza cada Ramo asignándole un color distintivo.
- **Creación Rápida de Evaluaciones:** Al crear una categoría, indica cuántas evaluaciones tendrá y se generarán automáticamente.
- **Personalización Visual:** Soporte para "Color Terciario" en la apariencia, nuevo modo de lista compacta y número de columnas ajustable para la vista en cuadrícula.

### [v1.1.6] - Modos de Vista y Opciones de Agenda
**Fecha**: Agosto 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.6.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.6/NotasApp-v1.1.6.apk)

**Novedades y Características:**
- **Escala de Notas:** Ahora puedes elegir si tu institución usa una escala de 0 a 100 o de 1 a 7 como predeterminada, y las nuevas asignaturas se ajustarán a esta regla automáticamente.
- **Modos de Vista (Lista, Cuadrícula, Compacta):** Cambia el diseño visual de tus asignaturas desde el menú superior y arrástralas manteniendo presionado para reordenarlas a tu gusto.
- **Edición Profunda:** Modifica los nombres, porcentajes y notas de aprobación mínimas de las Categorías y Evaluaciones manteniendo presionado cada elemento.
- **Actualización Dinámica:** Edita la nota de cualquier evaluación de forma directa; la calificación y el promedio se recalcularán al instante sin tener que presionar el botón de Enter.
- **Filtro de Exportación:** Al exportar tus calendarios (.ics), podrás seleccionar específicamente qué asignaturas deseas incluir, ideal para enviar horarios selectivos.
- **Exportar e Importar:** Exporta tus copias de seguridad de forma fácil usando el menú de compartir de Android (Drive, WhatsApp) e impórtalas utilizando el explorador de archivos nativo para restaurar todos tus datos.
### [v1.1.5] - Exportación de Horario Inteligente (Hotfix)
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.5.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.5/NotasApp-v1.1.5.apk)

**Novedades y Características:**
- **Manejo de Topes de Horario**: La imagen exportada del horario ahora divide las casillas inteligentemente si existen múltiples clases chocando en la misma hora, evitando que se superpongan visualmente.
- **Formato Visual Mejorado**: Las clases en el cuadro exportado cuentan con un nuevo y elegante diseño tipográfico (Paralelo arriba a la izquierda, Nombre de la asignatura en el centro, y Sala abajo a la derecha).
### [v1.1.4] - Opciones de Exportación y Limpieza
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.4.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.4/NotasApp-v1.1.4.apk)

**Novedades y Características:**
- **Exportar Horario a Imagen**: Nueva opción para guardar y compartir tu horario visualmente como una imagen (PNG).
- **Control de Notificaciones**: Nuevo interruptor global en Ajustes para encender y apagar todas las notificaciones fácilmente.
- **Limpieza de Caché**: Añadida la opción para visualizar y limpiar la caché (archivos temporales) y optimizar el almacenamiento.
- **Opciones Externas**: Al exportar la agenda o el horario (.ics), ahora puedes elegir "Abrir en otra App" para añadirlo rápidamente a tu calendario sin guardar el archivo manualmente.
- **Gestión de Semestres**: Manten presionado el chip del semestre para poder Renombrarlo o Eliminarlo por completo.

### [v1.1.3] - Apoyo al Desarrollo (Hotfix)
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.3.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.3/NotasApp-v1.1.3.apk)

**Novedades y Características:**
- **Botón de Donación**: Se ha añadido un botón en la configuración para aquellos que deseen apoyar voluntariamente el desarrollo continuo y mantenimiento de la aplicación. (Enlace corregido en v1.1.3 para soportar Android 11+).
- **Rediseño de Diálogos**: El nuevo menú de donación estrena un diseño más amigable y pulido.

---
### [v1.1.1] - Exportación ICS y Corrección de Sonidos
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.1.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.1/NotasApp-v1.1.1.apk)

**Novedades y Características:**
- **Exportación a Calendario**: Ahora puedes exportar tus clases y evaluaciones en formato `.ics` para integrarlos en Google Calendar, Outlook, Apple Calendar, etc.
- **Correcciones**: Resuelto el bug donde el botón de "Reproducir" sonido de notificación en la configuración no funcionaba tras cambiar de tono.

---
### [v1.1.0] - Widgets Nativos y Sonidos
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.1.0.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.1.0/notas-v1.1.0.apk)

**Novedades y Características:**
- **Reorganización de Ajustes**: La configuración ahora está separada en secciones lógicas (Apariencia, Notificaciones, Datos) para mayor limpieza.
- **Widgets de Inicio (Android Nativos)**: 
  - **Horario**: Estilo de lista por días (similar a Outlook), separando Lunes a Viernes con tus bloques asignados.
  - **Agenda**: Lista interactiva de todas tus evaluaciones futuras para mantenerte siempre al tanto.
- **Sonidos Personalizados**: Las notificaciones de clase y evaluación ahora incluyen audios (`.wav`) específicos para diferenciarlos fácilmente.
- **Corrección de Alertas en Curso**: Solucionado el problema donde las clases recién creadas y actualmente en curso no lanzaban la alerta de forma inmediata.

---
### [v1.0.9] - Widgets de Inicio y Horarios Personalizables
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.9.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.0.9/notas-v1.0.9.apk)

**Novedades y Características:**
- **Nuevos Widgets de Inicio**: Añade a tu pantalla de inicio el widget de **Horario** para ver tus clases de hoy, o el widget de **Agenda** para mantener a la vista tus próximas evaluaciones.
- **Recordatorios Personalizables**: Ahora puedes configurar desde los Ajustes con cuánta anticipación deseas recibir la alerta de una clase (ej: 5, 15, 30 min) y de una prueba (ej: 12, 24 horas).
- **Alertas Inmediatas**: Si programas o agregas una clase que se encuentra actualmente en curso, recibirás la notificación de inmediato para que no se te pase por alto.
- **Mejoras de Estabilidad**: Optimizaciones en la programación de notificaciones locales (`flutter_local_notifications`).

---
### [v1.0.8] - Reorganización y Copias de Seguridad
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.8.apk](https://github.com/OscarAcosta17/notas/releases/download/v1.0.8/notas-v1.0.8.apk)

**Novedades y Características:**
- **Copia de seguridad local**: Exporta e importa la base de datos de tus horarios y evaluaciones para evitar pérdida de datos o para migrar tu información.
- **Sonidos de Notificación Dinámicos**: Personaliza el sonido de las notificaciones para clases y evaluaciones. La app detecta automáticamente todos los sonidos colocados en la carpeta `android/app/src/main/res/raw`, ¡por lo que añadir nuevos tonos es muy sencillo!
- **Acerca de Notas**: Se movió la información de versión, actualizaciones, licencias y políticas a una sección dedicada y más ordenada.

---

### [v1.0.7] - Hotfix Auto-Updater (Memory Issue)
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.7.apk](./releases/notas-v1.0.7.apk)

**Novedades y Características:**
- **Descargas Estables**: Se corrigió un error crítico `OutOfMemory` que provocaba que la aplicación se cerrara al descargar actualizaciones OTA muy pesadas, migrando la descarga de memoria RAM pura a una escritura directa en disco mediante `IOSink`.

---

### [v1.0.6] - Correcciones y Edición de Agenda/Horario
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.6.apk](./releases/notas-v1.0.6.apk)

**Novedades y Características:**
- **Gestión Total**: Ahora puedes mantener presionado cualquier clase en tu horario o cualquier evaluación en la agenda para Editarla o Eliminarla rápidamente.
- **Correcciones Visuales**: Se ajustó la altura del botón "+" (FAB) en varias pantallas para evitar que se corte con el menú inferior.
- **Test de Notificaciones**: Nuevo botón en la configuración para comprobar que los avisos están funcionando.

### [v1.0.4] - Horario de Clases y Notificaciones
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.4.apk](./releases/notas-v1.0.4.apk)

**Novedades y Características:**
- **Horario de Clases**: Nueva pestaña para visualizar tu horario universitario distribuido en bloques y por día de la semana.
- **Notificaciones 15 min antes**: Agrega tus clases a los bloques y recibe un aviso inteligente antes de que empiecen.
- **Mejoras en la Agenda**: Las evaluaciones en la agenda ahora están ordenadas mes a mes.
- **Alertas de Pruebas**: Nuevos recordatorios automáticos 24 horas y 12 horas antes de cada certamen.
- **Gestión de Permisos**: Nuevo menú en Configuración para activar/desactivar notificaciones fácilmente.

---

### [v1.0.3] - Agenda y Rediseño de Navegación
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.3.apk](./releases/notas-v1.0.3.apk)

**Novedades y Características:**
- **Pestañas de Navegación**: Nuevo selector horizontal de semestres en la vista principal y burbuja de navegación inferior.
- **Agenda de Evaluaciones**: Nueva vista dedicada para organizar cronológicamente todas tus evaluaciones y sus fechas.
- **Widget de Android Mejorado**: Diseño más moderno con esquinas redondeadas y soporte para hora detallada de las evaluaciones.
- **Actualizaciones Silenciosas**: Sistema de notificaciones en segundo plano para avisarte de futuras actualizaciones.

---

### [v1.0.1] - Mejoras de Calidad de Vida (QoL)
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.1.apk](./releases/v1.0.1/NotasApp-v1.0.1.apk)

**Novedades y Características:**
- **Modo de Selección Múltiple**: Ahora puedes mantener presionado un Semestre o Ramo para entrar en un modo de selección, permitiendo eliminar múltiples elementos a la vez.
- **Edición Rápida**: Renombra Semestres y re-configura Ramos directamente desde la barra contextual superior al seleccionar un único elemento.
- **Limpieza de Interfaz**: Se removió el recuadro redundante de nota "Necesaria" dentro de los detalles del ramo, dando más espacio a la nota actual y un aspecto más limpio.
- **Actualizador Integrado**: Funcionalidad de auto-actualización probada y activa para las futuras versiones.

---

### [v1.0.0] - Lanzamiento Inicial y Mejoras Core
**Fecha**: Julio 2026

**📦 Enlace de Descarga:** [NotasApp-v1.0.0.apk](./releases/v1.0.0/NotasApp-v1.0.0.apk)

**Novedades y Características:**
- **Sistema de Notas Personalizable**: Opción de seleccionar sistema de notas de 1 a 7 o de 0 a 100 en la configuración.
- **Modo Oscuro Integrado**: Tematización inteligente que ajusta dinámicamente toda la interfaz visual.
- **Jerarquía Avanzada de Notas**: Creación de *Grupos de Evaluación* con un porcentaje global. Las notas dentro de los grupos pueden dividirse equitativamente o tener porcentajes específicos.
- **Control al 100%**: Validación algorítmica para asegurar que las notas de un ramo nunca superen el 100% de la ponderación total.
- **Aprobación Condicionada**: Posibilidad de exigir una nota mínima de aprobación por Categoría, y no solo por Ramo.
- **Edición Rápida (Inline)**: Escribe y modifica notas directamente desde la lista principal del ramo y visualiza el recálculo instantáneo.
- **Diseño Monocromático**: Interfaz premium, limpia y enfocada con alertas de color verde/rojo dependiendo si la nota necesaria se ha alcanzado.
- **Totalmente Offline**: Todo se guarda localmente usando bases de datos `sqflite`.

---

## 🚀 Empezar a Desarrollar Localmente

### Prerrequisitos
- Flutter SDK (v3.22 o superior)
- Dart SDK
- Android Studio / VS Code

### Instalación
1. Clona el repositorio.
2. Instala las dependencias:
   ```bash
   flutter pub get
   ```
3. Ejecuta la aplicación:
   ```bash
   flutter run
   ```

## 🛠 Tecnologías Principales
- **Framework**: Flutter (Android & Windows Desktop).
- **Gestión de Estado**: Riverpod (`flutter_riverpod` v3.x).
- **Base de Datos**: SQLite (`sqflite` en Android y `sqflite_common_ffi` en Windows/Linux, esquema v7).
- **Iconografía**: 6 estilos seleccionables en `AndroidManifest.xml` y `flutter_launcher_icons`.

## 📁 Estructura del Proyecto
- `lib/models`: Entidades de dominio y motor matemático (`Ramo`, `CategoriaEvaluacion`, `Evaluacion`, `Semestre`, `ClaseHorario`, `MoodleCourse`, `MoodleItem`).
- `lib/theme`: Sistema de diseño Android 17 / Material 3 Expressive (`NotasVisualTokens`, `AppTheme` y componentes reutilizables de cristal).
- `lib/utils`: Utilidades canónicas compartidas (`schedule_blocks.dart`).
- `lib/viewmodels`: Notifiers de Riverpod con sincronización hacia SQLite y `SharedPreferences`.
- `lib/views`: Vistas principales (`HomeView`, `SemestreDetailView`, `RamoDetailView`, `HorarioView`, `AgendaView`, `AulaView`), ajustes y diálogos modales.
- `lib/services`: SQLite (`DatabaseHelper`), almacenamiento seguro de sesión, gestión de caché (`AppCacheService`), sincronización en la nube (`CloudSyncService`), Aula USM (`aula_*.dart`), notificaciones, widgets nativos, exportadores (`.ics`, `.png`), diagnóstico (`BugReportService`) y actualizador OTA (`UpdaterService`).
- `test`: Suite de pruebas automatizadas (`widget_test.dart`, `math_engine_test.dart`, `database_migration_test.dart`, `moodle_and_security_test.dart`, `ics_and_cache_test.dart`).
- `releases/`: Directorio donde se almacenan instaladores locales de referencia.