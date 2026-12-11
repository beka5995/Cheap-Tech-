@echo off
setlocal
pushd "%~dp0" || exit /b 1
where flutter >nul 2>&1
if errorlevel 1 (
    echo Flutter is not in PATH. Install Flutter or add its bin directory to PATH.
    popd
    pause
    exit /b 1
)
call flutter build apk --release
if errorlevel 1 (
    echo.
    echo The build failed. Check the Flutter or Gradle error above.
    popd
    pause
    exit /b 1
)
if not exist "build\app\outputs\flutter-apk\app-release.apk" (
    echo The expected app-release.apk was not found.
    popd
    pause
    exit /b 1
)
echo.
echo Install app-release.apk on your Android phone.
explorer.exe /select,"%CD%\build\app\outputs\flutter-apk\app-release.apk"
popd
pause
