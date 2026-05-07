@echo off
setlocal

set "PROJECT_DIR=C:\xampp\htdocs\odoo_handheld"
set "ADB_EXE=C:\Users\suamy.lagos\AppData\Local\Android\sdk\platform-tools\adb.exe"
set "EMULATOR_EXE=C:\Users\suamy.lagos\AppData\Local\Android\sdk\emulator\emulator.exe"
set "AVD_NAME=handheld_test"
set "MYSQL_EXE=C:\xampp\mysql\bin\mysqld.exe"
set "MYSQL_INI=C:\xampp\mysql\bin\my.ini"

echo.
echo [1/5] Iniciando ADB...
call "%ADB_EXE%" start-server

echo.
echo [2/5] Verificando MySQL local...
netstat -ano | findstr ":3306" >nul
if errorlevel 1 (
  echo MySQL no esta activo. Iniciando MariaDB de XAMPP...
  start "MySQL" /min "%MYSQL_EXE%" --defaults-file="%MYSQL_INI%" --standalone
  timeout /t 5 /nobreak >nul
) else (
  echo MySQL ya esta escuchando en el puerto 3306.
)

echo.
echo [3/5] Verificando emulador Android...
call "%ADB_EXE%" devices | findstr /r /c:"emulator-[0-9][0-9][0-9][0-9]" >nul
if errorlevel 1 (
  echo No hay emulador conectado. Iniciando %AVD_NAME%...
  start "Android Emulator" "%EMULATOR_EXE%" -avd %AVD_NAME% -no-snapshot-load
  echo Esperando a que el emulador termine de arrancar...
  call "%ADB_EXE%" wait-for-device
  :wait_boot
  for /f "delims=" %%i in ('%ADB_EXE% shell getprop sys.boot_completed 2^>nul') do set "BOOT_OK=%%i"
  if not "%BOOT_OK%"=="1" (
    timeout /t 3 /nobreak >nul
    goto wait_boot
  )
) else (
  echo Emulador ya conectado.
)

echo.
echo [4/5] Limpiando logcat previo...
call "%ADB_EXE%" logcat -c

echo.
echo [5/5] Ejecutando Flutter en el emulador...
cd /d "%PROJECT_DIR%"
call flutter run -d emulator-5554

endlocal
