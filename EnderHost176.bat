@echo off
title EnderHost176 - Host Structure Generator
chcp 65001 >nul

set BASEDIR=%cd%\EnderHost176

echo ======================================
echo   EnderHost176 - Gerador de Estrutura
echo ======================================
echo.

if exist "%BASEDIR%" (
    echo A pasta EnderHost176 ja existe.
    echo Nada sera sobrescrito.
    pause
    exit
)

echo Criando estrutura base...
mkdir "%BASEDIR%"

:: Diretórios principais
mkdir "%BASEDIR%\app"
mkdir "%BASEDIR%\runtime"
mkdir "%BASEDIR%\runtime\java"
mkdir "%BASEDIR%\runtime\node"
mkdir "%BASEDIR%\runtime\playit"
mkdir "%BASEDIR%\logs"
mkdir "%BASEDIR%\backups"
mkdir "%BASEDIR%\servers"

:: Java
mkdir "%BASEDIR%\servers\java"

:: Java - Vanilla / Mods
mkdir "%BASEDIR%\servers\java\vanilla"
mkdir "%BASEDIR%\servers\java\forge"
mkdir "%BASEDIR%\servers\java\fabric"
mkdir "%BASEDIR%\servers\java\quilt"
mkdir "%BASEDIR%\servers\java\neoforge"

:: Java - Mods + Plugins (Hibridos)
mkdir "%BASEDIR%\servers\java\mohist"
mkdir "%BASEDIR%\servers\java\arclight"
mkdir "%BASEDIR%\servers\java\banner"
mkdir "%BASEDIR%\servers\java\cardboard"
mkdir "%BASEDIR%\servers\java\spongeforge"

:: Java - Plugins
mkdir "%BASEDIR%\servers\java\spigot"
mkdir "%BASEDIR%\servers\java\paper"
mkdir "%BASEDIR%\servers\java\purpur"
mkdir "%BASEDIR%\servers\java\folia"
mkdir "%BASEDIR%\servers\java\spongevanilla"

:: Java - Performance
mkdir "%BASEDIR%\servers\java\pufferfish"
mkdir "%BASEDIR%\servers\java\airplane"
mkdir "%BASEDIR%\servers\java\leaves"

:: Java - Proxies
mkdir "%BASEDIR%\servers\java\proxies"
mkdir "%BASEDIR%\servers\java\proxies\velocity"
mkdir "%BASEDIR%\servers\java\proxies\bungeecord"
mkdir "%BASEDIR%\servers\java\proxies\waterfall"

:: Bedrock
mkdir "%BASEDIR%\servers\bedrock"
mkdir "%BASEDIR%\servers\bedrock\official"
mkdir "%BASEDIR%\servers\bedrock\pocketmine"
mkdir "%BASEDIR%\servers\bedrock\nukkit"
mkdir "%BASEDIR%\servers\bedrock\powernukkitx"

:: Arquivo de identificacao
echo EnderHost176 Structure > "%BASEDIR%\ENDERHOST176.README.txt"
echo Criado em %date% %time% >> "%BASEDIR%\ENDERHOST176.README.txt"

echo.
echo ======================================
echo Estrutura criada com sucesso!
echo ======================================
echo.
echo Proximo passo:
echo - Instalar o aplicativo grafico (GUI)
echo - Downloads SOMENTE sob demanda
echo.
pause
