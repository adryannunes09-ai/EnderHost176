@echo off
title DEBUG - Gerenciador de Servidores MC

echo.
echo =============================================
echo    Dependencias ja instaladas - modo debug
echo =============================================
echo.

cd /d "C:\Users\Adon1\Desktop"

if not exist "servidor_minecraft_gui.py" (
    echo ERRO: Script nao encontrado!
    pause
    exit
)

echo Rodando o script em modo VERBOSO...
echo Se travar ou fechar rapido, veja o erro abaixo.
echo.

py -u servidor_minecraft_gui.py 2>&1 | more

if errorlevel 1 (
    echo.
    echo ERRO DETECTADO! Veja o traceback acima.
    echo Pressione qualquer tecla para fechar...
    pause
) else (
    echo Programa finalizado normalmente.
    pause
)