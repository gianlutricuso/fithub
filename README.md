# FitHub — suite de fitness todo en uno para iPhone

App nativa SwiftUI (iOS 17+). Todo queda en tu iPhone; a internet salen las fotos y textos de comida y los datos que usa el Coach (a la API de Claude), el número del código de barras que escaneás (a Open Food Facts) y, si creás una cuenta, tu respaldo.

## Qué hace

| Función | Cómo funciona |
|---|---|
| **Caminatas, carreras y bici** | GPS en segundo plano, mapa en vivo, distancia, ritmo, desnivel y calorías (por MET). Guarda la ruta y también la manda a Apple Salud. |
| **Detección del gimnasio** | Geofence (región circular) alrededor de tu gym. Al entrar/salir iOS despierta la app, registra llegada y salida, calcula el tiempo y te manda una notificación. Descarta visitas < 10 min. Si iOS avisa tarde, estima la salida y te pide revisarla; podés editar cualquier visita. |
| **Rutinas de fuerza** | Ejercicios, series, kilos y descanso con timer. Recuerda lo de la última vez y te avisa cuando hacés un récord. |
| **Peso** | Registro con gráfico y tendencia. Con dos semanas de datos estima tu gasto real y te propone una meta de calorías. |
| **Metas y rachas** | Días de gym y km por semana, a tu medida. |
| **Coach IA** | Análisis semanal y chat que conoce tus datos. |
| **Código de barras** | Valores de Open Food Facts, sin gastar créditos de la API. |
| **Entreno en vivo** | Tiempo, km y ritmo en la pantalla de bloqueo mientras grabás. |
| **Calorías con Claude** | Foto (cámara/galería) y/o texto → Claude estima kcal, proteína, carbos y grasas. Podés editar el resultado antes de guardar y se suma al día. |
| **Widgets** | Calorías (chico, mediano, grande y bloqueo), accesos rápidos, actividad, agua con botón para sumar, semana y rachas, gimnasio, peso y Coach. En iOS 18, botón de agua en el Centro de control. Se ven todos en Cuenta ▸ Ver widgets. |
| **Hoy** | Anillo grande de calorías, balance comida/ejercicio, macros, pasos (Apple Salud). |
| **Historial** | Semana, mes y año, comparación con el período anterior, récords y detalle de cada recorrido con mapa. |

## Cómo compilarla (necesitás una Mac con Xcode 15+)

Las apps de iPhone solo se pueden compilar con Xcode, que corre en macOS.

```bash
brew install xcodegen
cd FitHub
xcodegen generate
open FitHub.xcodeproj
```

1. En Xcode, seleccioná el target **FitHub** ▸ *Signing & Capabilities* ▸ elegí tu **Team**. Hacé lo mismo con **FitHubWidgets**.
2. Si cambiás el prefijo `com.fithub`, actualizalo en `project.yml`, y el App Group (`group.com.fithub.app`) también en `Shared/FitSnapshot.swift` (`AppGroup.base`).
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
FitHub/Models/FitLogic.swift Cálculos puros, probados con Tests/main.swift en cada compilación
FitHub/Services/             LocationTracker, GymMonitor, HealthService, ClaudeService, WidgetBridge
FitHub/Views/                Hoy, Entrenar, Comida, Gimnasio, Historial, Ajustes
FitHubWidgets/               Widgets (WidgetKit)
```

## Ideas para seguir

Apple Watch, varios gimnasios, medidas corporales y exportar a CSV.
