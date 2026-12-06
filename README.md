# FitHub — suite de fitness todo en uno para iPhone

App nativa SwiftUI (iOS 17+). Todo queda en tu iPhone; lo único que sale a internet son las fotos/textos de comida que mandás a la API de Claude.

## Qué hace

| Función | Cómo funciona |
|---|---|
| **Caminatas, carreras y bici** | GPS en segundo plano, mapa en vivo, distancia, ritmo, desnivel y calorías (por MET). Guarda la ruta y también la manda a Apple Salud. |
| **Detección del gimnasio** | Geofence (región circular) alrededor de tu gym. Al entrar/salir iOS despierta la app, registra llegada y salida, calcula el tiempo y te manda una notificación. Descarta visitas < 10 min. |
| **Calorías con Claude** | Foto (cámara/galería) y/o texto → Claude estima kcal, proteína, carbos y grasas. Podés editar el resultado antes de guardar y se suma al día. |
| **Widgets** | Anillo de calorías (chico, mediano, pantalla de bloqueo circular/rectangular/inline) y widget de actividad (pasos, km, minutos de gym). |
| **Hoy** | Anillo grande de calorías, balance comida/ejercicio, macros, pasos (Apple Salud). |
| **Historial** | Gráficos de 7 días de km y calorías, detalle de cada recorrido con mapa. |

## Cómo compilarla (necesitás una Mac con Xcode 15+)

Las apps de iPhone solo se pueden compilar con Xcode, que corre en macOS.

```bash
brew install xcodegen
cd FitHub
xcodegen generate
open FitHub.xcodeproj
```

1. En Xcode, seleccioná el target **FitHub** ▸ *Signing & Capabilities* ▸ elegí tu **Team**. Hacé lo mismo con **FitHubWidgets**.
2. Si cambiás el prefijo `com.fithub`, actualizalo en `project.yml`, y el App Group (`group.com.fithub.app`) también en `Shared/FitSnapshot.swift` (variable `appGroup`).
3. Conectá tu iPhone y ejecutá (⌘R). **Usá un iPhone real**: el simulador no tiene HealthKit completo, geofencing ni cámara.
4. Con la cuenta gratuita de Apple la app se instala 7 días y hay que reinstalarla; con la cuenta de desarrollador (99 USD/año) dura un año y podés usar TestFlight.

> Sin Mac: podés usar un Mac en la nube (MacinCloud, etc.) o un servicio de CI como Codemagic.

## Primer uso

1. **Ajustes (⚙︎ en Hoy)**: poné tu meta de calorías, tu peso y pegá tu API key de Anthropic (console.anthropic.com). Tocá *Probar conexión*.
2. Aceptá el permiso de **Apple Salud** y de ubicación.
3. **Gimnasio**: estando dentro del gym tocá *Usar mi ubicación actual como gimnasio* y después *Activar detección automática*. En el diálogo de iOS elegí **«Permitir siempre»** (sin eso no funciona con la app cerrada).
4. **Widgets**: mantené apretada la pantalla de inicio ▸ `+` ▸ FitHub.

## Notas honestas

- **No pude compilar ni probar este código** (fue escrito en Windows, sin Xcode). Es probable que Xcode marque algún detalle menor en el primer build; los errores son fáciles de corregir y puedo ayudarte con ellos si me pegás el mensaje.
- La detección de gym con geofence tiene un retraso natural: iOS avisa la salida unos minutos *después* de que te alejaste, y el radio mínimo efectivo ronda los 100–150 m. Siempre podés corregir o agregar visitas a mano.
- Las calorías de los entrenos son estimaciones por MET; las de las comidas son estimaciones de Claude (revisalas, sobre todo con porciones difíciles de ver).
- Tu API key se guarda en el Keychain del iPhone. Para una app publicada en el App Store conviene un backend propio que guarde la clave, en vez de pedírsela a cada usuario.

## Estructura

```
project.yml                  Definición del proyecto (XcodeGen)
Shared/                      Código compartido app + widgets (snapshot, anillo)
FitHub/Models/Models.swift   SwiftData: Workout, GymVisit, FoodEntry + estadísticas
FitHub/Services/             LocationTracker, GymMonitor, HealthService, ClaudeService, WidgetBridge
FitHub/Views/                Hoy, Entrenar, Comida, Gimnasio, Historial, Ajustes
FitHubWidgets/               Widgets (WidgetKit)
```

## Ideas para seguir

Live Activity con el entreno en la pantalla de bloqueo, Apple Watch, rutinas y series de gimnasio, peso corporal y gráficos de progreso, recordatorios, y que Claude te dé un resumen semanal.
