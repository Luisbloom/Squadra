# Flutter en Windows: entorno y problemas conocidos

## Rutas

- Flutter SDK: `C:\src\flutter`. Android SDK: `C:\Android\Sdk`. Ninguno puede estar en una ruta con espacios: el usuario de Windows tiene un espacio en el nombre.
- La terminal de VS Code se abre en la carpeta del espacio de trabajo, no en la del proyecto. Antes de cualquier comando de Flutter, entra en la carpeta que contiene `pubspec.yaml`:

  ```
  cd "ruta\al\proyecto"
  ```

## Problemas y solución

| Síntoma | Causa | Solución |
| --- | --- | --- |
| «Waiting for another flutter command to release the startup lock» y no avanza | Flutter instalado con `git clone --depth 1`: su comprobación de versión (`git fetch --tags`) descarga todo el historial y se cuelga | Arreglo definitivo, una vez: `git -C C:\src\flutter fetch --unshallow --tags`. Para salir del paso: `flutter --no-version-check <comando>` y cerrar los `dart.exe` y `git.exe` colgados |
| Un comando de Supabase no cambia la base de datos de la nube | En la CLI 3, `db push`, `db pull` y `db dump` trabajan contra la base de datos local si no se indica `--remote` | Añadir `--remote=<ref>` (o `--remote=<url>`); ver [PRODUCCION.md](PRODUCCION.md) |
| «Expected to find project root in current working directory» | La terminal no está en la carpeta del proyecto | `cd` a la carpeta con `pubspec.yaml` |
| `flutter build apk` falla con «Could not close incremental caches» | El proyecto está en un disco y la caché de Pub en otro | Añadir `kotlin.incremental=false` a `android/gradle.properties` |
| Todo en rojo en el editor tras `flutter clean` | Se borró `.dart_tool` | `flutter pub get` |
| Los datos guardados desaparecen al relanzar en Chrome | `flutter run -d chrome` usa un perfil temporal | Recargar la página sin cerrar, o probar en Android |
| La primera compilación de Android tarda mucho | Gradle y el NDK se descargan la primera vez | Esperar; las siguientes son rápidas |

## Lanzar la app

```
flutter run -d chrome
flutter run -d chrome --web-port 3000   # puerto fijo, necesario para login con OAuth
flutter run                             # emulador o móvil conectado
```

Con la app en marcha: `r` recarga conservando el estado, `R` reinicia, `q` sale.
