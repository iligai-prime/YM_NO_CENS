@echo off
cd /d "%~dp0"
set PATH=%PATH%;C:\Users\levvo\flutter\bin
if not exist "build\web\index.html" (
  echo Building Wave Music release for PC...
  call C:\Users\levvo\flutter\bin\flutter.bat build web --release
)
echo Starting Wave Music server...
start "Wave Music Server" /min cmd /c "C:\Users\levvo\flutter\bin\dart.bat run tool/local_proxy.dart"
timeout /t 2 /nobreak >nul
start "" "C:\Program Files\Google\Chrome\Application\chrome.exe" --app=http://127.0.0.1:8787 --window-size=430,880
