pragma Singleton
import QtQuick

// UI strings. The English text is the key; Spanish is looked up when Settings.language is "es".
// A string without an entry shows as written. Reads Settings.language, so bindings re-evaluate live.
QtObject {
    readonly property string lang: Settings.language
    readonly property bool es: lang === "es"

    function tr(s) {
        if (!es) return s;
        const v = dict[s];
        return v !== undefined ? v : s;
    }

    // "2 hours, 5 minutes" (uptime -p) -> "2 horas, 5 minutos"
    function duration(s) {
        if (!es) return s;
        return s.replace(/\bweeks?\b/g, "semanas").replace(/\bdays?\b/g, "días").replace(/\bhours?\b/g, "horas").replace(/\bminutes?\b/g, "minutos");
    }

    readonly property var dict: ({
        "Activation": "Activación", "Button only": "Solo botón",
        "Changing this option restarts Siri. Finish your current request first.": "Cambiar esta opción reinicia Siri. Termina primero tu petición actual.",
        "Could not change activation.": "No se pudo cambiar la activación.",
        "Listening…": "Escuchando…", "Speaking…": "Hablando…", "Working…": "Trabajando…",
        "Understanding your request…": "Entendiendo tu petición…", "Finished": "Terminado",
        "Cancelled": "Cancelado", "Needs your attention": "Necesita tu atención",
        "Could not contact Siri.": "No se pudo contactar con Siri.", "Cancel task": "Cancelar tarea",
        "Press the mascot or the Siri button to speak.": "Pulsa la mascota o el botón de Siri para hablar.",
        "Choose how to start Siri.": "Elige cómo activar Siri.",
        "Show responses without speaking or playing sounds.": "Muestra las respuestas sin hablar ni reproducir sonidos.",
        "Siri uses its own voice engine. In Quiet mode, responses appear on screen.": "Siri usa su propio motor de voz. En Quiet, las respuestas aparecen en pantalla.",
        "Preparing Siri…": "Preparando Siri…", "Transcribing…": "Transcribiendo…",
        // assistant mascot
        "Assistant": "Asistente", "Show mascot": "Mostrar mascota",
        "In the bottom-right corner of your display.": "En la esquina inferior derecha de tu pantalla.",
        "Visibility": "Visibilidad", "Always visible": "Siempre visible",
        "Only while using Siri": "Solo al usar Siri",
        "Hide Siri automatically when the request ends or is cancelled.": "Oculta Siri al terminar o cancelar la petición.",
        "Sphere": "Esfera", "Cone": "Cono", "Rounded cube": "Cubo redondeado",
        "Cloud": "Nube", "Drop": "Gota", "Flower": "Flor",
        "Color": "Color", "Choose…": "Elegir…", "Mascot color": "Color de la mascota",
        "Reduce motion": "Reducir movimiento",
        "Keep the mascot still without automatic blinking.": "Mantiene la mascota quieta, sin parpadeo automático.",
        "The mascot's appearance is independent of the voice assistant.": "La apariencia de la mascota es independiente del asistente de voz.",
        // sidebar + window
        "System Settings": "Ajustes del Sistema", "Search": "Buscar",
        "Wi-Fi": "Wi-Fi", "Bluetooth": "Bluetooth", "Sound": "Sonido", "Battery": "Batería",
        "About": "Acerca de", "Appearance": "Apariencia", "Control Center": "Centro de control",
        "Wallpaper": "Fondo de pantalla", "Language & Region": "Idioma y región",
        // language pane
        "Language": "Idioma", "Interface language": "Idioma de la interfaz",
        "Changes the language of the menu bar and System Settings.": "Cambia el idioma de la barra de menús y de Ajustes del Sistema.",
        // shared
        "Connect": "Conectar", "Disconnect": "Desconectar", "Forget": "Olvidar", "Cancel": "Cancelar", "Join": "Unirse",
        "Remove": "Quitar", "Connected": "Conectado", "Not connected": "No conectado", "Mute": "Silenciar",
        // control center / menu bar
        "Menu Bar": "Barra de menús", "How the bar at the top of every screen is drawn.": "Cómo se dibuja la barra en la parte superior de cada pantalla.",
        "Style": "Estilo",
        "Liquid Glass floats as a glass capsule; Transparent has no background; Opaque is a dark strip.": "Liquid Glass flota como una cápsula de cristal; Transparente no tiene fondo; Opaco es una franja oscura.",
        "Liquid Glass": "Liquid Glass", "Transparent": "Transparente", "Opaque": "Opaco",
        // appearance
        "Light": "Claro", "Dark": "Oscuro", "Auto": "Automático", "Accent color": "Color de énfasis",
        "Cursor": "Cursor", "Advanced settings": "Configuración avanzada", "Choose which pointers keep their own image. At least one stays on.": "Elige qué cursores conservan su imagen. Al menos uno queda activado.", "Arrow": "Flecha", "Hand (links)": "Manita (enlaces)", "Text (I-beam)": "Texto (I)", "Grab and move": "Agarrar y mover", "Resize": "Redimensionar", "Crosshair": "Cruz", "Busy": "Ocupado", "Help": "Ayuda", "Not allowed": "No permitido", "Copy and alias": "Copiar y alias", "Zoom": "Zoom", "Pencil": "Lápiz", "Apple": "Apple", "Astrax": "Astrax", "The original macOS pointer, or the Astrax one.": "El cursor original de macOS, o el de Astrax.",
        // wifi
        "Wi-Fi is turned off": "El Wi-Fi está apagado", "Connected to ": "Conectado a ", "Ethernet": "Ethernet",
        "No cable": "Sin cable", "Networks": "Redes", "Known network": "Red conocida", "Secured": "Protegida", "Open": "Abierta",
        "Password": "Contraseña",
        // bluetooth
        "Pairing…": "Emparejando…", "Connecting…": "Conectando…", "Disconnecting…": "Desconectando…",
        "Now discoverable as “": "Visible ahora como “", "No Bluetooth adapter found": "No se encontró adaptador Bluetooth",
        "Scan for new devices": "Buscar dispositivos nuevos",
        "Turn on to see nearby devices you can pair with.": "Actívalo para ver dispositivos cercanos con los que emparejar.",
        "My Devices": "Mis dispositivos", "No paired devices yet. Turn on scanning above to find some.": "Aún no hay dispositivos emparejados. Activa la búsqueda de arriba para encontrar alguno.",
        "Nearby Devices": "Dispositivos cercanos",
        // sound
        "Output": "Salida", "Input": "Entrada", "Output volume": "Volumen de salida", "Input volume": "Volumen de entrada",
        // battery
        "Charge": "Carga", "Status": "Estado", "Time until full": "Tiempo hasta carga completa", "Time remaining": "Tiempo restante",
        "Battery health": "Salud de la batería", "Charging": "Cargando", "On battery": "Con batería", "Fully charged": "Carga completa", "Empty": "Vacía",
        "No battery found: this computer runs on mains power.": "No se encontró batería: este equipo funciona con corriente.",
        "Power Mode": "Modo de energía", "Profile": "Perfil",
        "Performance and Power Saver come from the system power service.": "Rendimiento y Ahorro de energía vienen del servicio de energía del sistema.",
        "Power Saver": "Ahorro de energía", "Balanced": "Equilibrado", "Performance": "Rendimiento",
        // wallpaper
        "None (iShell draws no wallpaper)": "Ninguno (iShell no dibuja fondo)", "Current wallpaper": "Fondo actual", "Fit": "Ajuste",
        "Fill Screen": "Llenar pantalla", "Fit to Screen": "Ajustar a pantalla", "Center": "Centrar",
        "Built-in": "Integrados", "Pictures": "Imágenes", "Folder": "Carpeta",
        "Pictures in this folder are listed below.": "Las imágenes de esta carpeta aparecen abajo.",
        "No pictures in this folder": "No hay imágenes en esta carpeta",
        "Lavender": "Lavanda", "Aurora": "Aurora", "Sunset": "Atardecer", "Ocean": "Océano", "Graphite": "Grafito",
        // about
        "Name": "Nombre", "Operating System": "Sistema operativo", "Kernel": "Kernel", "Processor": "Procesador",
        "Graphics": "Gráficos", "Memory": "Memoria", "Storage": "Almacenamiento", "Uptime": "Tiempo encendido",
        // menus
        "About This PC": "Acerca de este equipo", "System Settings…": "Ajustes del Sistema…", "Lock Screen": "Bloquear pantalla",
        "Sleep": "Suspender", "Restart…": "Reiniciar…", "Shut Down…": "Apagar…", "Log Out…": "Cerrar sesión…",
        "Click again to confirm": "Haz clic otra vez para confirmar",
        "Close Window": "Cerrar ventana", "Enter Full Screen": "Pantalla completa", "Float / Tile": "Flotante / Mosaico",
        "Move to Previous Workspace": "Mover al espacio anterior", "Move to Next Workspace": "Mover al espacio siguiente",
        "Wi-Fi Settings…": "Ajustes de Wi-Fi…", "Battery Settings…": "Ajustes de Batería…",
        "Off": "Apagado", "On": "Activado", "Unavailable": "No disponible", "Dark Mode": "Modo oscuro",
        "Not Playing": "Sin reproducción", "Display": "Pantalla",
        "Screenshot": "Captura de pantalla", "Capture": "Capturar", "Entire Screen": "Pantalla completa", "Selection": "Selección",
        "Window": "Ventana", "Timer 5 s": "Temporizador 5 s", "Open Screenshots Folder": "Abrir carpeta de capturas",
        // dock, island, startup
        "Desktop & Dock": "Escritorio y Dock",
        "Dynamic Island": "Dynamic Island",
        "Startup Screen": "Pantalla de inicio",
        "Show the Dock": "Mostrar el Dock",
        "Automatically hide and show the Dock": "Ocultar y mostrar el Dock automáticamente",
        "Keep visible on an empty desktop": "Mantener visible en un escritorio vacío",
        "Show on all displays": "Mostrar en todas las pantallas",
        "Reserve space for the Dock": "Reservar espacio para el Dock",
        "Windows do not go under it. Does not apply with auto-hide.": "Las ventanas no pasan por debajo. No aplica con ocultar automático.",
        "Look": "Aspecto",
        "Size": "Tamaño",
        "Magnification": "Ampliación",
        "Magnification amount": "Cantidad de ampliación",
        "Behavior": "Comportamiento",
        "Show running apps": "Mostrar apps abiertas",
        "Show indicators for open apps": "Mostrar indicadores de apps abiertas",
        "Show app name on hover": "Mostrar nombre de la app al pasar el mouse",
        "Auto-hide delay": "Retraso al ocultar",
        "Drag an icon in the Dock to reorder it; right-click an app to pin or unpin it.": "Arrastra un icono del Dock para reordenarlo; clic derecho en una app para fijarla o quitarla.",
        "Replace notification popups": "Reemplazar avisos de notificación",
        "Replace volume and brightness overlay": "Reemplazar el aviso de volumen y brillo",
        "Follow the focused display": "Seguir la pantalla enfocada",
        "Hide when idle": "Ocultar en reposo",
        "Glass opacity": "Opacidad del cristal",
        "Refraction": "Refracción",
        "Bounce": "Rebote",
        "Position": "Posición",
        "Horizontal": "Horizontal",
        "Vertical": "Vertical",
        "Edge margin": "Margen del borde",
        "What it shows": "Qué muestra",
        "Notifications": "Notificaciones",
        "Notification duration": "Duración de notificaciones",
        "Music": "Música",
        "Lyrics": "Letras",
        "Volume": "Volumen",
        "Microphone": "Micrófono",
        "Brightness": "Brillo",
        "Caps Lock and Num Lock": "Bloq Mayús y Bloq Num",
        "Airplane mode": "Modo avión",
        "Charger": "Cargador",
        "Bluetooth devices": "Dispositivos Bluetooth",
        "USB devices": "Dispositivos USB",
        "Clipboard": "Portapapeles",
        "File changes": "Cambios en archivos",
        "Watched folders": "Carpetas vigiladas",
        "Downloads": "Descargas",
        "Documents": "Documentos",
        "Videos": "Videos",
        "Background": "Fondo",
        "Black": "Negro",
        "White": "Blanco",
        "Logo color": "Color del logo",
        "Automatic": "Automático",
        "Logo size": "Tamaño del logo",
        "Progress bar": "Barra de progreso",
        "Use this startup screen": "Usar esta pantalla de inicio",
        "Rebuilds the boot image and asks for your password. It shows on the next boot.": "Reconstruye la imagen de arranque y pide tu contraseña. Se ve en el próximo arranque.",
        "Working…": "Trabajando…",
        "Use": "Usar",
        "Go back to the Serpantinum splash": "Volver al splash de Serpantinum",
        "Restore": "Restaurar",
        "Save to": "Guardar en",
        "Screenshots": "Capturas",
        "Timer": "Temporizador",
        "None": "Ninguno",
        "5 Seconds": "5 segundos",
        "10 Seconds": "10 segundos",
        "Options": "Opciones",
        "Show Floating Thumbnail": "Mostrar miniatura flotante",
        "Remember Last Selection": "Recordar última selección",
        "Show Mouse Pointer": "Mostrar el puntero",
        "Record": "Grabar",
        "Stop": "Detener",
        "Shape": "Forma",
        "Island": "Isla",
        "Notch": "Notch",
        "Island floats like a pill; Notch hangs from the top edge of the screen.": "La isla flota como una píldora; el Notch cuelga del borde superior de la pantalla.",
        "Notch width": "Ancho del notch",
        "Notch height": "Alto del notch",
        "Videos in this folder are listed below.": "Los videos de esta carpeta aparecen abajo.",
        "Play sound": "Reproducir sonido",
        "Pause when windows cover the desktop": "Pausar cuando las ventanas tapan el escritorio",
        "Saves battery and GPU; the video resumes on an empty workspace.": "Ahorra batería y GPU; el video sigue en un espacio vacío.",
        "No videos in this folder": "No hay videos en esta carpeta",
        // notifications
        "Notification Center": "Centro de notificaciones", "Notification": "Notificación",
        "Clear All": "Borrar todo", "Show Less": "Mostrar menos", "more": "más", "now": "ahora",
        "No events today": "Sin eventos hoy", "Focus": "Concentración", "Do Not Disturb": "No molestar",
        "Banners and sounds stay off; notifications still reach Notification Center. Critical alerts still show.": "Sin banners ni sonidos; las notificaciones siguen llegando al Centro de notificaciones. Las alertas críticas sí se muestran.",
        "Notification Style": "Estilo de notificación", "Show banners": "Mostrar banners",
        "Top right slides them in under the menu bar, like macOS; Dynamic Island hands them to the island.": "Arriba a la derecha entran bajo la barra de menús, como en macOS; Dynamic Island se las pasa a la isla.",
        "Top right": "Arriba a la derecha", "Banner duration": "Duración del banner", "Show previews": "Mostrar previsualizaciones",
        "Off shows only the title, not the message.": "Desactivado muestra solo el título, no el mensaje.",
        "Play sound for notifications": "Reproducir sonido con las notificaciones",
        // bar
        "Desktop": "Escritorio"
    })
}
