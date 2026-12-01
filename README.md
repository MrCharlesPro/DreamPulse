# DreamPulse

Aplicación Flutter para registrar noches de sueño, revisar tendencias y mantener una rutina de descanso. Hive conserva los datos localmente para permitir el uso sin conexión; con una cuenta, DreamPulse sincroniza registros y perfil con Supabase.

## Arquitectura

```text
presentation (pantallas, widgets y ChangeNotifier)
             ↓
domain (entidades, servicios de estadísticas y contratos)
             ↑
data (repositorios y fuentes Hive / JSON)

services (BLE, simulación de wearable, sincronización y avisos locales)
```

- `domain/` define los modelos de sueño, usuario, dispositivo y estadísticas, más los contratos de repositorio y reglas independientes de UI.
- `data/` implementa la persistencia Hive y carga inicial desde `assets/mock_sleep.json`.
- `services/` encapsula el acceso Bluetooth, la fuente simulada, la sincronización y las notificaciones.
- `presentation/` contiene pantallas y controladores Provider. `DashboardScreen` e `HistoryScreen` son `StatelessWidget`; el formulario de registro, perfil y navegación conservan estado local con `StatefulWidget`.
- `core/` concentra el tema oscuro, constantes de diseño, formateo y estados vacíos compartidos.

## Funciones

- Registro manual con fecha y hora, cruce de medianoche, duración calculada, validación y calidad de 1 a 5.
- Dashboard con último descanso, puntaje animado de 0 a 100, gráfico semanal, acciones rápidas para iniciar/cerrar una noche y resumen.
- Historial con selector mensual, búsqueda por fecha, rango, origen, orden, edición y eliminación con confirmación/deshacer.
- Perfil editable con edad, hora de descanso ideal y meta de 4 a 12 horas.
- Estadísticas para rangos de 7 y 30 días, incluyendo tabla mensual animada con horas/calidad, promedios, deuda, consistencia e insights basados en etiquetas.
- Rachas y logros por metas cumplidas; notas y etiquetas por noche (café, estrés, ejercicio, pantallas y alcohol).
- Exportación compartible del historial a CSV/PDF, además de respaldo y restauración JSON local.
- Consejos de higiene del sueño y recordatorio diario configurable.
- Wearable simulado para demostración sin reloj. El modo Bluetooth busca y conecta dispositivos BLE cercanos.
- Sincronización offline-first con Supabase: autenticación por correo, registros, perfil, lecturas del wearable y actualizaciones en tiempo real.

## Conexión con Supabase

1. En el proyecto Supabase compartido, ejecuta el contenido de `docs/schema.sql` en **SQL Editor** antes de iniciar la app. El esquema configura las tablas, RLS, triggers y publicación realtime; la app no modifica ese esquema.
2. Revisa `lib/core/supabase_config.dart` y configura la URL del proyecto y su **publishable key** (también llamada anon key). La URL y la clave publicable incluidas son las del proyecto DreamPulse:

   ```dart
   static const url = 'https://wrokqyzsfvjayknnszzv.supabase.co';
   static const publishableKey = 'sb_publishable_6AmJzNijGAEQdRnbjxivTw_w-ojPy8r';
   ```

3. Ejecuta `flutter pub get` y luego `flutter run`. Crea una cuenta o inicia sesión con el mismo correo y contraseña de la web. Supabase conserva la sesión; los cambios locales pendientes se envían al recuperar la conexión.
4. Nunca incluyas una `service_role` key en la app. La protección de datos depende de RLS y de las políticas de usuario del esquema.

Hive permanece como almacenamiento local. Los registros se aíslan por usuario, y las altas/bajas pendientes se procesan al sincronizar. La pantalla Perfil muestra el estado, los pendientes y el botón **Sincronizar ahora**.

## Seguridad

- La autenticación de cuentas se realiza con Supabase Auth y la sesión persistente del SDK; las contraseñas no se escriben en Hive.
- La contraseña se oculta inicialmente y debe tener al menos 6 caracteres. Los errores comunes de autenticación y conexión se presentan en español.
- La clave incluida es únicamente la publicable. Nunca agregues una `service_role` key al cliente móvil; usa políticas RLS para el aislamiento.

## Requisitos y ejecución

- Flutter/Dart compatibles con `environment.sdk: ^3.12.2`.
- Android con permisos de Internet, Bluetooth y notificaciones; la primera compilación necesita resolver dependencias Gradle.

```powershell
flutter pub get
flutter run
```

La app carga `assets/mock_sleep.json` una única vez en el almacenamiento inicial. Si se borran los datos de la aplicación, se inicializa de nuevo desde el JSON.

## Pruebas y compilación

```powershell
flutter analyze
flutter test test/unit
flutter test test/integration
flutter test integration_test -d <dispositivo>
flutter build apk --release
```

Las pruebas siguen la pirámide para el registro de sueño: unitarias sin Hive/UI, integración con Hive real en un directorio temporal y E2E de la app en un emulador o dispositivo. Para ejecutar la E2E se necesita un dispositivo Android conectado o un emulador iniciado.

APK generado en `build/app/outputs/flutter-apk/app-release.apk`.

### PWA y GitHub Pages

Hive utiliza `hive_flutter` con `Hive.initFlutter()`, que guarda datos web en IndexedDB. Para compilar la PWA de este repositorio:

```powershell
flutter build web --release --base-href /DreamPulse/
```

Publica el contenido de `build/web` con GitHub Pages (por ejemplo, mediante GitHub Actions que suba ese directorio como Pages artifact). En el repositorio, abre **Settings → Pages**, selecciona el despliegue con GitHub Actions y confirma el dominio. GitHub Pages sirve el sitio con HTTPS; activa **Enforce HTTPS** cuando aparezca esa opción. Si usas un repositorio con otro nombre, cambia `/DreamPulse/` por `/<nombre-del-repositorio>/` en `--base-href`.

## Decisiones y limitaciones

- Hive almacena mapas sin generadores ni sincronización remota; los datos permanecen en el dispositivo.
- Las nuevas claves `notas` y `etiquetas` son opcionales al leer mapas existentes, conservando la compatibilidad con datos Hive anteriores.
- La tabla mensual clasifica la duración con relación a la meta y calcula un promedio sobre las noches registradas del mes, no sobre días vacíos.
- La fuente simulada crea noches ficticias y permite demostrar búsqueda, vinculación y sincronización de forma offline.
- BLE es dependiente del fabricante. La app maneja permisos, búsqueda, conexión y desconexión, pero no hay un perfil GATT universal para noches de sueño; integrar lecturas reales requiere el servicio/características documentados por el wearable objetivo.
- `flutter_blue_plus` requiere cumplir su licencia correspondiente al tipo de distribución. Esta versión selecciona la categoría educativa/no lucrativa.
- Google Fonts tiene desactivada la descarga en ejecución para mantener el comportamiento offline; si Poppins no está disponible localmente se usa la fuente de sistema.
- El APK usa firma de depuración para facilitar la instalación de evaluación. Para publicar en Play Store, configura firma de release propia.

## Capturas

Pendientes de agregar desde un dispositivo o emulador Android.
