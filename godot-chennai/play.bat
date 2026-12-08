@echo off
setlocal
set "GODOT_RC=%USERPROFILE%\bin\godot-4.8-rc1\Godot_v4.8-rc1_win64_console.exe"
if exist "%GODOT_RC%" (
    call "%GODOT_RC%" --path "%~dp0." %*
) else (
    where godot >nul 2>nul
    if not errorlevel 1 (
        call godot --path "%~dp0." %*
    ) else if exist "%USERPROFILE%\bin\godot.bat" (
        call "%USERPROFILE%\bin\godot.bat" --path "%~dp0." %*
    ) else (
        echo Godot was not found in PATH or "%USERPROFILE%\bin\godot.bat".
        exit /b 1
    )
)
endlocal
