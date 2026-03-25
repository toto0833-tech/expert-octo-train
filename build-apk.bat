@echo off
chcp 65001 >nul
title 工地管理系統 — APK 自動打包工具
color 0A

echo ╔══════════════════════════════════════════════╗
echo ║     工地管理系統 APK 自動打包工具             ║
echo ║     請確保電腦已連上網路再繼續                ║
echo ╚══════════════════════════════════════════════╝
echo.

:: ── 檢查是否以系統管理員身份執行 ──────────────────
net session >nul 2>&1
if %errorLevel% neq 0 (
    echo [!] 請以「系統管理員」身份執行此腳本
    echo     右鍵點擊 build-apk.bat → 以系統管理員身份執行
    pause
    exit /b 1
)

:: ── 設定路徑 ────────────────────────────────────────
set PROJECT_DIR=%~dp0apk-project
set TOOLS_DIR=C:\apk-tools
set NODE_INSTALLER=%TOOLS_DIR%\node-installer.msi
set JDK_INSTALLER=%TOOLS_DIR%\jdk-installer.msi
set SDK_DIR=C:\apk-tools\android-sdk
set CMDLINE_TOOLS_ZIP=%TOOLS_DIR%\cmdline-tools.zip
set OUTPUT_APK=%PROJECT_DIR%\android\app\build\outputs\apk\debug\app-debug.apk

mkdir "%TOOLS_DIR%" 2>nul

:: ════════════════════════════════════════════════════
:: STEP 1 — 安裝 Node.js
:: ════════════════════════════════════════════════════
echo [1/6] 檢查 Node.js...
where node >nul 2>&1
if %errorLevel% equ 0 (
    for /f "tokens=1" %%v in ('node -v') do set NODE_VER=%%v
    echo      已安裝 Node.js %NODE_VER%，跳過
) else (
    echo      下載 Node.js LTS 中...
    powershell -Command "Invoke-WebRequest -Uri 'https://nodejs.org/dist/v20.11.0/node-v20.11.0-x64.msi' -OutFile '%NODE_INSTALLER%'" 2>nul
    if not exist "%NODE_INSTALLER%" (
        echo [錯誤] Node.js 下載失敗，請確認網路連線後重試
        pause & exit /b 1
    )
    echo      安裝 Node.js 中（請稍候）...
    msiexec /i "%NODE_INSTALLER%" /quiet /norestart
    :: 重新載入 PATH
    for /f "tokens=2*" %%a in ('reg query "HKLM\SYSTEM\CurrentControlSet\Control\Session Manager\Environment" /v Path 2^>nul') do set "PATH=%%b"
    echo      Node.js 安裝完成
)

:: ════════════════════════════════════════════════════
:: STEP 2 — 安裝 JDK 17
:: ════════════════════════════════════════════════════
echo.
echo [2/6] 檢查 Java JDK 17...
where java >nul 2>&1
if %errorLevel% equ 0 (
    for /f "tokens=3" %%v in ('java -version 2^>^&1 ^| findstr /i "version"') do set JAVA_VER=%%v
    echo      已安裝 Java %JAVA_VER%，跳過
) else (
    echo      下載 JDK 17 中...
    powershell -Command "Invoke-WebRequest -Uri 'https://github.com/adoptium/temurin17-binaries/releases/download/jdk-17.0.10+7/OpenJDK17U-jdk_x64_windows_hotspot_17.0.10_7.msi' -OutFile '%JDK_INSTALLER%'" 2>nul
    if not exist "%JDK_INSTALLER%" (
        echo [錯誤] JDK 下載失敗
        pause & exit /b 1
    )
    echo      安裝 JDK 17 中（請稍候）...
    msiexec /i "%JDK_INSTALLER%" /quiet /norestart ADDLOCAL=FeatureMain,FeatureEnvironment,FeatureJarFileRunWith,FeatureJavaHome
    setx JAVA_HOME "C:\Program Files\Eclipse Adoptium\jdk-17.0.10.7-hotspot" /M >nul 2>&1
    set "PATH=%PATH%;C:\Program Files\Eclipse Adoptium\jdk-17.0.10.7-hotspot\bin"
    echo      JDK 17 安裝完成
)

:: ════════════════════════════════════════════════════
:: STEP 3 — 安裝 Android SDK Command-line Tools
:: ════════════════════════════════════════════════════
echo.
echo [3/6] 檢查 Android SDK...
if exist "%SDK_DIR%\platform-tools\adb.exe" (
    echo      Android SDK 已存在，跳過
) else (
    echo      下載 Android SDK Command-line Tools 中...
    powershell -Command "Invoke-WebRequest -Uri 'https://dl.google.com/android/repository/commandlinetools-win-11076708_latest.zip' -OutFile '%CMDLINE_TOOLS_ZIP%'" 2>nul
    if not exist "%CMDLINE_TOOLS_ZIP%" (
        echo [錯誤] Android SDK 下載失敗
        pause & exit /b 1
    )
    echo      解壓縮 SDK 中...
    mkdir "%SDK_DIR%\cmdline-tools" 2>nul
    powershell -Command "Expand-Archive -Path '%CMDLINE_TOOLS_ZIP%' -DestinationPath '%SDK_DIR%\cmdline-tools' -Force"
    rename "%SDK_DIR%\cmdline-tools\cmdline-tools" "latest" 2>nul

    :: 設定環境變數
    setx ANDROID_SDK_ROOT "%SDK_DIR%" /M >nul
    set "ANDROID_SDK_ROOT=%SDK_DIR%"
    set "PATH=%PATH%;%SDK_DIR%\cmdline-tools\latest\bin;%SDK_DIR%\platform-tools"

    echo      接受 SDK 授權條款並安裝必要元件...
    echo y | "%SDK_DIR%\cmdline-tools\latest\bin\sdkmanager.bat" --sdk_root="%SDK_DIR%" "platform-tools" "platforms;android-33" "build-tools;33.0.2" >nul 2>&1
    echo      Android SDK 安裝完成
)

:: 確保環境變數已設定
set "ANDROID_SDK_ROOT=%SDK_DIR%"
set "PATH=%PATH%;%SDK_DIR%\cmdline-tools\latest\bin;%SDK_DIR%\platform-tools"

:: ════════════════════════════════════════════════════
:: STEP 4 — 安裝 npm 套件 + Capacitor CLI
:: ════════════════════════════════════════════════════
echo.
echo [4/6] 安裝專案套件...
cd /d "%PROJECT_DIR%"
if not exist "node_modules" (
    call npm install --loglevel=error
    if %errorLevel% neq 0 (
        echo [錯誤] npm install 失敗
        pause & exit /b 1
    )
)
echo      套件安裝完成

:: ════════════════════════════════════════════════════
:: STEP 5 — 初始化 Capacitor Android 專案
:: ════════════════════════════════════════════════════
echo.
echo [5/6] 建立 Android 專案...
if not exist "%PROJECT_DIR%\android" (
    call npx cap add android --loglevel=error
    if %errorLevel% neq 0 (
        echo [錯誤] cap add android 失敗
        pause & exit /b 1
    )
)

:: 同步網頁程式碼
call npx cap sync android --loglevel=error

:: 自動加入 AndroidManifest 權限
set MANIFEST=%PROJECT_DIR%\android\app\src\main\AndroidManifest.xml
powershell -Command "(Get-Content '%MANIFEST%') -replace '<uses-permission android:name=""android.permission.INTERNET""/>', '<uses-permission android:name=""android.permission.INTERNET""/>`n    <uses-permission android:name=""android.permission.CAMERA""/>`n    <uses-permission android:name=""android.permission.READ_MEDIA_IMAGES""/>`n    <uses-permission android:name=""android.permission.WRITE_EXTERNAL_STORAGE"" android:maxSdkVersion=""29""/>' | Set-Content '%MANIFEST%'"
echo      Android 專案設定完成

:: ════════════════════════════════════════════════════
:: STEP 6 — Gradle 建置 APK
:: ════════════════════════════════════════════════════
echo.
echo [6/6] 建置 APK 中（約 3-8 分鐘，請耐心等候）...
cd /d "%PROJECT_DIR%\android"
call gradlew.bat assembleDebug --no-daemon --quiet
if %errorLevel% neq 0 (
    echo.
    echo [錯誤] APK 建置失敗，請確認：
    echo   1. JAVA_HOME 是否正確設定
    echo   2. ANDROID_SDK_ROOT 是否正確設定
    echo   3. 網路是否正常（Gradle 需要下載相依套件）
    echo.
    echo 詳細錯誤請執行：gradlew.bat assembleDebug
    pause & exit /b 1
)

:: ════════════════════════════════════════════════════
:: 完成！複製 APK 到專案根目錄
:: ════════════════════════════════════════════════════
echo.
if exist "%OUTPUT_APK%" (
    copy "%OUTPUT_APK%" "%~dp0工地管理系統.apk" >nul
    echo ╔══════════════════════════════════════════════╗
    echo ║  ✅  APK 建置成功！                          ║
    echo ║                                              ║
    echo ║  檔案：工地管理系統.apk                      ║
    echo ║  位置：與此腳本同一資料夾                    ║
    echo ║                                              ║
    echo ║  安裝方式：                                  ║
    echo ║  1. 將 APK 傳到 Android 手機                 ║
    echo ║  2. 手機上點擊 APK 安裝                      ║
    echo ║  3. 若出現警告，允許「安裝未知來源應用程式」 ║
    echo ╚══════════════════════════════════════════════╝
    echo.
    :: 開啟資料夾方便找到 APK
    explorer "%~dp0"
) else (
    echo [錯誤] 找不到輸出的 APK 檔案，請檢查建置錯誤
)

pause
