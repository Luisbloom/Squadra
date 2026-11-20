# Publicar la app web en servidor propio

El usuario aloja en un VPS o en su Mac mini de casa, sin abrir puertos del router. No propongas hostings gestionados salvo que los pida.

Carga las skills `multi-stage-dockerfile`, `docker-compose-patterns` y, según cómo se publique, `tailscale` o `cloudflare-one`.

## Esquema

1. **Compilar:** `flutter build web` genera `build/web`, una web estática.
2. **Imagen Docker multi-stage:** una fase con Flutter compila la web y otra con Nginx la sirve. La imagen final solo lleva Nginx y los archivos estáticos.
3. **Nginx:** sirve `build/web` y redirige cualquier ruta a `index.html` con `try_files $uri $uri/ /index.html;`, para que funcionen las rutas de la app y la vuelta del login con OAuth.
4. **`docker compose`:** levanta el contenedor con `restart: unless-stopped` y un health check.
5. **Publicar sin abrir puertos:**
   - **Tailscale Serve:** solo para los equipos de tu red Tailscale.
   - **Tailscale Funnel:** público en internet, con HTTPS automático en el dominio `*.ts.net`.
   - **Túnel de Cloudflare:** público en tu dominio, con HTTPS y, si hace falta, acceso protegido con Cloudflare Access.

## Comprobaciones

- [ ] `docker compose config --quiet` sin errores.
- [ ] La web carga en la dirección pública y al recargar una ruta interna no da 404.
- [ ] Si usa Supabase, la dirección pública está en las Redirect URLs y el login funciona.
- [ ] Ningún secreto en la imagen ni en el repositorio: solo la clave publicable de Supabase.

Versiones, vuelta atrás, caché del navegador, copias de seguridad y monitorización: [PRODUCCION.md](PRODUCCION.md).

## CI/CD (opcional)

Con `github-actions-templates`: al subir a la rama principal, ejecutar `flutter analyze` y `flutter test`, construir la imagen y desplegarla en el servidor a través de Tailscale.
