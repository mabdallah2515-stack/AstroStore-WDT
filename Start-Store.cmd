@echo off
setlocal
cd /d "%~dp0"
set "ASPNETCORE_ENVIRONMENT=Development"
set "DOTNET_ENVIRONMENT=Development"
echo AstroGear - WDT Astronomy Store
where dotnet >nul 2>&1
if errorlevel 1 (echo Install the .NET 8 SDK first. & pause & exit /b 1)
echo Checking and caching real product photographs...
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0Download-Photos.ps1"
if errorlevel 1 echo Some photos could not be cached. Continuing with remote image fallback.
dotnet build "online_store\online_store.csproj"
if errorlevel 1 (echo Build failed. & pause & exit /b 1)
echo Open http://localhost:5294 when Now listening on appears.
dotnet run --project "online_store\online_store.csproj" --no-build --no-launch-profile --urls "http://localhost:5294"
if errorlevel 1 pause
