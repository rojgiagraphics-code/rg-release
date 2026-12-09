# Informe RG

Informe local de RG Optimizer, RG Motion, RG TOOL (Completo y Ropa), RG OS, RG Apps y RG Blender. Lee versiones instaladas, estado del motor de RG Motion y **fecha y categoría general** del último error visible en sus registros. No copia el texto de los registros, licencias, claves, códigos de equipo, ajustes, proyectos ni rutas personales.

En GitHub, descarga el ZIP del repositorio (**Code → Download ZIP**), extrae la carpeta `soporte` y haz doble clic en `Informe-RG.cmd`. Los archivos Markdown y JSON quedan en **Documentos\Informe RG** para revisarlos antes de compartirlos. También se puede ejecutar desde PowerShell 5.1:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\soporte\Informe-RG.ps1
powershell -NoProfile -ExecutionPolicy Bypass -File .\soporte\Informe-RG.ps1 -ConsultarActualizaciones
powershell -NoProfile -ExecutionPolicy Bypass -File .\soporte\Informe-RG.ps1 -Recibos .\recibos-propios.json
```

`-ConsultarActualizaciones` consulta los manifiestos públicos de `rg-release` por HTTPS. Solo envía las peticiones normales a GitHub; no sube el informe ni datos del equipo. La versión consultada es **informativa**: el script no verifica la firma, no descarga instaladores y no actualiza programas. Sin este parámetro funciona sin red. `-Salida <carpeta>` elige dónde dejar los dos archivos.

El JSON usa el esquema `rg-diagnostico/1`. `registro_presente` y `ultima_modificacion` indican que existe un registro local y cuándo cambió; no prueban que el error siga ocurriendo. La versión de RG OS no está expuesta en su clave local: se informa la edición. Los resultados de las baterías de desarrollo y el rendimiento de una PC no se deducen de los archivos de una instalación de cliente.

Con `-Recibos` se pueden añadir pruebas verificadas por separado. El archivo es una lista JSON con solo `producto`, `version`, `resultado` (`bien`, `falla`, `incompleta`), `tipo` (`vm`, `bateria`, `manual`) y `fecha` (`AAAA-MM-DD`); ver [ejemplo](recibos.ejemplo.json). El informe solo muestra un recibo cuando su versión coincide con la instalada. Otros campos se descartan y nunca se copian. El script **no valida la autenticidad** del recibo ni vuelve a ejecutar la prueba.

Para probar que el informe no copie datos sensibles de archivos vecinos:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\soporte\Pruebas.ps1
```
