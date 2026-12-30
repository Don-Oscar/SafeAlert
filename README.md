# SafeAlert

SafeAlert es una aplicación móvil académica para reportar incidentes y consultar su estado en un mapa. La versión 0.7 integra Flutter, Supabase y OpenStreetMap.

<table>
  <tr>
    <td><img src="docs/capturas/mapa.png" alt="Mapa de incidentes con filtros y marcadores de prueba" width="280"></td>
    <td><img src="docs/capturas/reporte.png" alt="Formulario de reporte con foto opcional y ubicación" width="280"></td>
  </tr>
</table>

*Capturas con datos de prueba.*

## Funciones

- Reporte de incidentes con categoría, descripción, ubicación aproximada y foto opcional.
- Mapa con filtros por categoría y estado, ficha del incidente y actualizaciones con Supabase Realtime.
- Inicio de sesión con Google y consulta de los reportes propios.
- Políticas de acceso por fila en PostgreSQL y almacenamiento privado para las fotos.

El mapa usa `flutter_map` y OpenStreetMap. La app solicita la ubicación de forma puntual. El canal de Realtime se gestiona por sesión y actualiza la vista cuando cambian los incidentes.

## Ejecutar el proyecto

Necesitas Flutter 3.41 o posterior, el SDK de Android y un proyecto de Supabase de pruebas. Usa macOS y Xcode si vas a compilar para iOS.

1. Ejecuta los archivos de `supabase/migrations/` en orden por fecha en un proyecto de Supabase nuevo.
2. Habilita Google como proveedor de autenticación en Supabase. En el cliente OAuth de Google, registra como URI autorizada `https://<PROJECT_REF>.supabase.co/auth/v1/callback`. En **Supabase → Authentication → URL Configuration**, añade `com.example.safealert://login-callback/` como redirección permitida.
3. Copia `config/supabase.example.json` a `config/supabase.local.json`. Usa la URL y la clave pública de tu proyecto. Supabase gestiona el secreto de Google.
4. Ejecuta estos comandos desde la raíz, con un dispositivo Android conectado o un emulador activo.

```powershell
flutter pub get
flutter run --dart-define-from-file=config/supabase.local.json
```

El JSON local está excluido de Git. Usa cuentas y reportes de prueba en el entorno de demostración.

## Pruebas

```powershell
flutter analyze
flutter test
```

Las pruebas de Flutter cubren autenticación, navegación, reportes, filtros del mapa y eventos de Realtime. Se pueden ejecutar sin una instancia de Supabase. `supabase/tests/` contiene pruebas de base de datos y almacenamiento para un proyecto de pruebas con las migraciones aplicadas.

## Alcance

Prototipo académico. Incluye consulta y reporte de incidentes. La edición de reportes, el panel del operador y la publicación en tiendas quedan fuera de la versión 0.7.
