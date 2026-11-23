@echo off
rem =============================================================================
rem  SIGH-CBG Poste : construit l'installateur Windows.
rem  Usage :  build_windows.bat
rem  Resultat : build\installer\SIGH_Poste_Setup_<version>.exe  (+ .sha256)
rem  S'arrete a la PREMIERE etape qui echoue, en la nommant.
rem  SIGH_ADMIN (OBLIGATOIRE) : secret d'administration de la mere, d'au moins 16 caracteres, jamais 'admin-local'.
rem     Sans lui (ou faible), la construction S'ARRETE : un poste de production ne demarre pas en mere sans secret solide.
rem     Le secret n'est jamais affiche ni ecrit dans le depot (voir docs/guides/LANCER-EN-LOCAL.md).
rem  SIGH_JEU (facultatif) : 'aucun' (DEFAUT) = l'installateur ne contient AUCUNE donnee de demonstration (patients, factures, stocks...) : seules la configuration
rem     et les referentiels sont embarques, l'onglet 'Jeux de test' et les commandes du jeu disparaissent. 'complet' = installateur de demonstration (jeu entier).
rem  Prerequis : Flutter (Desktop Windows), Visual Studio 2022 (C++), Inno Setup 6.
rem  PRD : docs/prd/PRD-POSTE-installateur-windows.md
rem =============================================================================
setlocal EnableExtensions EnableDelayedExpansion
cd /d "%~dp0"

set "EXE=sigh_poste.exe"
set "SORTIE=build\windows\x64\runner\Release"

echo.
echo [1/9] Prerequis
where flutter >nul 2>&1 || ( echo ECHEC : flutter est introuvable dans le PATH. & goto :echec )
set "ISCC="
where ISCC.exe >nul 2>&1 && set "ISCC=ISCC.exe"
if not defined ISCC if exist "%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe" set "ISCC=%ProgramFiles(x86)%\Inno Setup 6\ISCC.exe"
if not defined ISCC if exist "%ProgramFiles%\Inno Setup 6\ISCC.exe" set "ISCC=%ProgramFiles%\Inno Setup 6\ISCC.exe"
if not defined ISCC if exist "%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe" set "ISCC=%LOCALAPPDATA%\Programs\Inno Setup 6\ISCC.exe"
if not defined ISCC ( echo ECHEC : Inno Setup 6 est introuvable ^(ISCC.exe^). Installez-le : https://jrsoftware.org/isdl.php & goto :echec )
echo   flutter : OK ^| ISCC : %ISCC%

echo.
echo   Secret d'administration ^(SIGH_ADMIN^)
if not defined SIGH_ADMIN ( echo ECHEC : la variable d'environnement SIGH_ADMIN n'est pas definie. Definissez-la ^(16 caracteres au moins^) avant de construire un poste de production. & goto :echec )
if /I "%SIGH_ADMIN%"=="admin-local" ( echo ECHEC : SIGH_ADMIN vaut la valeur de developpement : elle est refusee pour un poste de production. Definissez un secret d'au moins 16 caracteres. & goto :echec )
powershell -NoProfile -Command "if ($env:SIGH_ADMIN.Trim().Length -lt 16) { exit 1 }"
if errorlevel 1 ( echo ECHEC : SIGH_ADMIN est trop court ^(moins de 16 caracteres^) ou vide. Definissez un secret d'au moins 16 caracteres. & goto :echec )
echo   SIGH_ADMIN : OK ^(valeur non affichee^)

echo.
echo   Jeu de demonstration ^(SIGH_JEU^)
if not defined SIGH_JEU set "SIGH_JEU=aucun"
if /I not "%SIGH_JEU%"=="aucun" if /I not "%SIGH_JEU%"=="complet" ( echo ECHEC : SIGH_JEU doit valoir 'aucun' ^(defaut, livraison sans jeu^) ou 'complet'. Valeur lue : %SIGH_JEU%. & goto :echec )
echo   SIGH_JEU : %SIGH_JEU%

echo.
echo [2/9] Fermeture de l'application ^(un sqlite3.dll verrouille ferait echouer le build^)
taskkill /F /IM %EXE% >nul 2>&1
taskkill /F /IM flutter_tester.exe >nul 2>&1
echo   OK

echo.
echo [3/9] Version ^(source unique : pubspec.yaml^)
set "VERSION="
for /f "usebackq delims=" %%V in (`powershell -NoProfile -Command "$m = Select-String -Path 'pubspec.yaml' -Pattern '^version:\s*([0-9]+\.[0-9]+\.[0-9]+)' | Select-Object -First 1; if ($m) { $m.Matches[0].Groups[1].Value }"`) do set "VERSION=%%V"
if not defined VERSION ( echo ECHEC : aucune ligne "version: x.y.z" lisible dans pubspec.yaml. & goto :echec )
echo   version : %VERSION%

echo.
echo [4/9] flutter pub get
call flutter pub get || ( echo ECHEC : flutter pub get. & goto :echec )

echo.
echo [5/9] Generation de code ^(build_runner^)
findstr /R /C:"^  build_runner:" pubspec.yaml >nul 2>&1
if errorlevel 1 (
  echo   build_runner n'est pas declare dans pubspec.yaml : etape sautee.
) else (
  call dart run build_runner build || ( echo ECHEC : dart run build_runner build. & goto :echec )
)

echo.
echo [6/9] flutter build windows --release
call flutter build windows --release --dart-define=SIGH_ADMIN=%SIGH_ADMIN% --dart-define=SIGH_JEU=%SIGH_JEU% || ( echo ECHEC : flutter build windows --release. Fermez l'application et tout flutter_tester, puis relancez. & goto :echec )

echo.
echo [6b/9] Livraison sans jeu ^(vidage PHYSIQUE des assets du build^)
set "JEU_ASSETS=%SORTIE%\data\flutter_assets\assets\donnees\jeu"
set "JEU_PREPARE=build\jeu_livraison"
if /I not "%SIGH_JEU%"=="aucun" ( echo   SIGH_JEU=complet : le jeu de demonstration COMPLET est embarque. & goto :jeu_fait )
set "SIGH_JEU_SORTIE=%CD%\%JEU_PREPARE%"
call flutter test tool\preparer_jeu_livraison.dart || ( echo ECHEC : preparation des assets sans jeu ^(tool\preparer_jeu_livraison.dart^). & goto :echec )
if not exist "%JEU_PREPARE%\referentiels.json" ( echo ECHEC : %JEU_PREPARE%\referentiels.json n'a pas ete produit. & goto :echec )
if exist "%JEU_ASSETS%" rmdir /S /Q "%JEU_ASSETS%"
mkdir "%JEU_ASSETS%" || ( echo ECHEC : creation de %JEU_ASSETS%. & goto :echec )
copy /Y "%JEU_PREPARE%\*.json" "%JEU_ASSETS%\" >nul || ( echo ECHEC : copie des assets sans jeu vers %JEU_ASSETS%. & goto :echec )
rem Controle : le dossier d'assets du build a exactement les fichiers prepares, et aucun fichier d'activite n'y figure.
powershell -NoProfile -Command "$a=@(Get-ChildItem -LiteralPath '%JEU_ASSETS%' -Filter *.json -Name | Sort-Object); $p=@(Get-ChildItem -LiteralPath '%JEU_PREPARE%' -Filter *.json -Name | Sort-Object); $act='patients','factures','consultations','mouvements','lots','ordonnances','ecritures','admissions'; $x=@($a | Where-Object { $act -contains ($_ -replace '\.json$','') }); if ($a.Count -ne $p.Count -or $x.Count -gt 0) { exit 1 }"
if errorlevel 1 ( echo ECHEC : le dossier d'assets du build contient encore des fichiers d'activite du jeu de demonstration. & goto :echec )
echo   OK : aucune donnee de demonstration dans l'installateur
:jeu_fait

echo.
echo [7/9] Runtime Visual C++ ^(un poste neuf peut ne pas l'avoir : l'application ne demarrerait pas, sans message^)
for %%D in (msvcp140.dll vcruntime140.dll vcruntime140_1.dll) do (
  if not exist "%SystemRoot%\System32\%%D" ( echo ECHEC : %%D est introuvable dans %SystemRoot%\System32. Installez le "Microsoft Visual C++ Redistributable 2015-2022 x64". & goto :echec )
  copy /Y "%SystemRoot%\System32\%%D" "%SORTIE%\" >nul || ( echo ECHEC : copie de %%D vers %SORTIE%. & goto :echec )
  echo   %%D copiee
)

echo.
echo   Moteur de lecture des scans ^(Tesseract, SIGH_OCR^)
if /I "%SIGH_OCR%"=="aucun" (
  echo   SIGH_OCR=aucun : installateur SANS moteur ^(la lecture des scans restera desactivee^)
) else (
  node ..\..\tools\ocr\telecharger-tesseract.mjs --verifier >nul 2>&1
  if errorlevel 1 (
    node ..\..\tools\ocr\telecharger-tesseract.mjs || ( echo ECHEC : moteur Tesseract non prepare ^(Node et 7-Zip requis ; SIGH_OCR=aucun pour construire sans moteur^). & goto :echec )
  )
  echo   Tesseract : OK ^(installer\ocr, empreintes verifiees^)
)

echo.
echo [8/9] Verification des fichiers a installer ^(le premier absent est nomme^)
for %%F in ("%SORTIE%\%EXE%" "%SORTIE%\flutter_windows.dll" "%SORTIE%\sqlite3mc.dll" "%SORTIE%\data\app.so" "%SORTIE%\data\icudtl.dat" "%SORTIE%\data\flutter_assets" "windows\runner\resources\app_icon.ico" "installer\sigh_poste.iss") do (
  if not exist %%F ( echo ECHEC : fichier ou dossier manquant : %%~F & goto :echec )
)
echo   OK

echo.
echo [9/9] Installateur ^(Inno Setup^)
"%ISCC%" /Qp /DAppVersion=%VERSION% installer\sigh_poste.iss || ( echo ECHEC : la compilation Inno Setup a echoue ^(voir le message ci-dessus^). & goto :echec )

set "SETUP=build\installer\SIGH_Poste_Setup_%VERSION%.exe"
if not exist "%SETUP%" ( echo ECHEC : %SETUP% n'a pas ete produit. & goto :echec )
for /f "usebackq delims=" %%H in (`powershell -NoProfile -Command "(Get-FileHash -Algorithm SHA256 '%SETUP%').Hash.ToLower()"`) do set "SHA=%%H"
> "%SETUP%.sha256" echo !SHA!  SIGH_Poste_Setup_%VERSION%.exe
for %%S in ("%SETUP%") do set "TAILLE=%%~zS"

echo.
echo ============================================================
echo  TERMINE : %SETUP%
echo  Taille  : !TAILLE! octets
echo  SHA-256 : !SHA!
echo ============================================================
endlocal
exit /b 0

:echec
echo.
echo *** CONSTRUCTION INTERROMPUE ***
endlocal
exit /b 1
