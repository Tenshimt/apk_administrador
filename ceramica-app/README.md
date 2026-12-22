# Cerámica — app Flutter

App multiplataforma (web, Android, iOS, Windows, Linux y macOS) para el backend de `../ceramica-backend`.
Interfaz en español y montos en bolivianos (Bs). La lógica de negocio está en el backend; la app muestra datos y envía órdenes.

## Fase 1 (hecha)
- Inicio de sesión y registro de tienda, con renovación automática del token.
- Panel del día: ventas, ganancia (solo dueño/administrador), cobrado, deudas por cobrar y stock bajo.
- Almacén: productos por m², caja o unidad, m² por caja, ajustes de stock con motivo, movimientos y alertas de stock bajo.
- Ventas: cliente (o nuevo cliente), productos por cajas o por m² (cajas completas), descuento, pago total, parcial o a crédito, cobro, anulación y comprobante.

## Roles
| Rol | Puede |
|---|---|
| Dueño / Administrador | Todo, incluido crear productos, ajustar stock y anular ventas |
| Cajero | Vender y cobrar |
| Solo lectura | Solo mirar |

## Ejecutar en local
```bash
# Terminal 1: backend
cd ceramica-backend
python -m venv .venv && source .venv/bin/activate
pip install -r requirements.txt
python -m scripts.seed
uvicorn main:app --reload

# Terminal 2: app web
cd ceramica-app
flutter pub get
flutter run -d chrome --web-port 8080 --dart-define=API_URL=http://localhost:8000
```
Datos de ejemplo: tienda `ceramica-san-martin`, dueño `admin@ceramica.demo` / `Admin1234!`, cajero `cajero@ceramica.demo` / `Cajero123!`.

`API_URL` define el servidor. El backend acepta por defecto los orígenes `http://localhost:3000` y `http://localhost:8080` (variable `CORS_ORIGINS`).

## Estructura
```
lib/
  core/        cliente HTTP, sesión y tokens, formatos de Bs, roles, widgets comunes
  features/
    auth/      inicio de sesión y registro
    shell/     navegación (barra inferior en celular, lateral en pantallas anchas)
    dashboard/ panel del día
    inventory/ almacén, producto, ajustes de stock
    sales/     ventas, comprobante, cobro y anulación
    clients/   selección y alta rápida de clientes
```
Cada módulo tiene su modelo, su repositorio (llamadas al backend) y sus pantallas.

## Pruebas
```bash
flutter analyze
flutter test
```
