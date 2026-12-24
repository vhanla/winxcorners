# Dependencias externas de WinXCorners

El proyecto resuelve hoy estas unidades desde el *Library Path* del registro de
Delphi (HKCU\Software\Embarcadero\BDS\37.0\Library\Win32). Para hacer el repo
reproducible sin inflar el historial de Git, copia solo las unidades listadas
a las rutas relativas ya configuradas en `DCC_UnitSearchPath` del `.dproj`
(`lib\Metro`, `lib\ATTabs`, `lib\DragDropSuite`, `lib\mORMot2\core`) y añade
la carpeta `lib\` al `.gitignore` si no quieres versionarlas, o versiona solo
las unidades concretas que uses.

| Unidades | Usadas por | Ruta en la máquina de desarrollo | Destino en el repo |
|---|---|---|---|
| `XMenu`, `XCheckbox`, `XCombobox` | `frmSettings`, `frmAdvanced`, `Main` (vía `frmSettings`) | `G:\DELPHI\Codigobit\Metro\src\` | `lib\Metro\` |
| `attabs` | `frmAdvanced` | `F:\components\GUI\ATTabs\attabs\attabs.pas` | `lib\ATTabs\` |
| `Tabs` | `frmAdvanced` | Sin `.pas` localizado en disco: llega con el paquete ATTabs (DCU). Verificar qué archivo lo provee antes de mover `lib\ATTabs\` | `lib\ATTabs\` |
| `DragDrop`, `DropTarget`, `DragDropFile` (+ dependencias internas de la suite que requieran) | `frmAppsList` | `F:\components\GUI\DragDropSuite\Source\` | `lib\DragDropSuite\` |
| `mormot.core.base`, `mormot.core.json`, `mormot.core.text`, `mormot.core.unicode`, `mormot.core.rtti` | `uLayoutEngine` | `F:\components\General\mORMot2\src\core\` | `lib\mORMot2\core\` |

Notas:

- **No** se copia la suite completa de mORMot2 ni de DragDropSuite: solo las
  unidades anteriores (y sus dependencias transitivas directas si el
  compilador las pide).
- `pngimage` y `DwmApi` se resuelven con las unidades nativas de Delphi 13.2
  (`Vcl.Imaging.pngimage`, `Winapi.DwmApi`). Las antiguas copias locales
  `thirparty\pngimage_.pas` y `thirparty\DwmApi_.pas` se retiraron del repo
  por no ser resolubles por nombre de unidad y no utilizarse.
- Las unidades propias ya versionadas en `thirparty\` (GDIP, VirtualDesktop,
  DirectDraw, XGraphics, etc.) no requieren acción.
