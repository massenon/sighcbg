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
rem Date de construction (AAAA-MM-JJ) montree par l'ecran "A propos" (11/12/2026).
set "DATE_CONSTRUCTION="
for /f "usebackq delims=" %%D in (`powershell -NoProfile -Command "Get-Date -Format yyyy-MM-dd"`) do set "DATE_CONSTRUCTION=%%D"
echo   construction : %DATE_CONSTRUCTION%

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
call flutter build windows --release --dart-define=SIGH_ADMIN=%SIGH_ADMIN% --dart-define=SIGH_JEU=%SIGH_JEU% --dart-define=SIGH_VERSION=%VERSION% --dart-define=SIGH_DATE_CONSTRUCTION=%DATE_CONSTRUCTION% || ( echo ECHEC : flutter build windows --release. Fermez l'application et tout flutter_tester, puis relancez. & goto :echec )

rem RENDU DES PDF SCANNES POUR L'OCR (decision du 10/12/2026) : PDFium (paquet printing, licences Apache 2.0 / BSD-3-Clause) doit etre a cote de l'executable ;
rem l'installateur le prend avec le reste du dossier Release. La premiere construction le telecharge (bblanchon/pdfium-binaries), les suivantes le reprennent du cache du build.
if not exist "%SORTIE%\pdfium.dll" ( echo ECHEC : pdfium.dll absent de %SORTIE% : sans lui, un PDF scanne ne se lit pas ^(RENDU_PAGES_ABSENT^). Verifier l'acces au telechargement de PDFium a la construction. & goto :echec )
echo   pdfium.dll : OK ^(rendu des PDF scannes^)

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
echo   Coordonnees de l'editeur ^(graine de l'installation, fichier PRIVE hors depot^)
rem Decision de la Direction (25/11/2026) : le depot est PUBLIC, il ne contient aucune coordonnee. Le fichier prive %USERPROFILE%\.sigh-cbg\couverture.json (ou SIGH_COUVERTURE)
rem donne les cles editeur, editeurAdditionnel, maitriseOeuvre et relais (adresse du relais proposee a l'activation) ; elles sont recopiees dans installer\donnees-editeur.json (ignore par git), que l'installateur pose a cote de
rem l'executable. Les valeurs ne sont jamais affichees. Sans le fichier prive, la construction CONTINUE et l'ecran dira "A saisir".
set "GRAINE_PRIVEE=%USERPROFILE%\.sigh-cbg\couverture.json"
if defined SIGH_COUVERTURE set "GRAINE_PRIVEE=%SIGH_COUVERTURE%"
set "GRAINE_EDITEUR=%CD%\installer\donnees-editeur.json"
if exist "%GRAINE_EDITEUR%" del /Q "%GRAINE_EDITEUR%"
if not exist "%GRAINE_PRIVEE%" ( echo   ATTENTION : fichier prive des coordonnees absent ^(.sigh-cbg\couverture.json^) : installateur SANS graine, coordonnees de l'editeur "A saisir". & goto :graine_faite )
powershell -NoProfile -Command "try { $j = Get-Content -Raw -Encoding UTF8 -LiteralPath $env:GRAINE_PRIVEE | ConvertFrom-Json } catch { exit 3 }; $o = [ordered]@{}; foreach ($k in 'editeur','editeurAdditionnel','maitriseOeuvre','relais') { if ($j.$k) { $o[$k] = $j.$k } }; if ($o.Count -eq 0) { exit 2 }; try { [IO.File]::WriteAllText($env:GRAINE_EDITEUR, ($o | ConvertTo-Json -Depth 6), (New-Object System.Text.UTF8Encoding $false)) } catch { exit 1 }; exit 0"
if errorlevel 3 ( echo ECHEC : le fichier prive des coordonnees n'est pas un JSON lisible. Corrigez-le, ou deplacez-le pour construire sans graine. & goto :echec )
if errorlevel 2 ( echo   ATTENTION : le fichier prive ne porte aucune des cles editeur, editeurAdditionnel, maitriseOeuvre : installateur SANS graine. & goto :graine_faite )
if errorlevel 1 ( echo ECHEC : ecriture de installer\donnees-editeur.json. & goto :echec )
echo   OK : graine des coordonnees de l'editeur preparee ^(valeurs non affichees^)
:graine_faite

rem LES AGENTS ET LEURS COMPTES (Direction, 25/11/2026) : livraison\agents\donnees-agents.json (ecrit par tool\preparer_agents.dart depuis le fichier prive, hors depot) est recopie dans installer\ ; il ne porte que les empreintes des mots de passe.
set "AGENTS_FICHIER=%CD%\..\..\livraison\agents\donnees-agents.json"
if exist "%CD%\installer\donnees-agents.json" del /Q "%CD%\installer\donnees-agents.json"
if exist "%AGENTS_FICHIER%" ( copy /Y "%AGENTS_FICHIER%" "%CD%\installer\donnees-agents.json" >nul & echo   OK : agents et comptes de la clinique poses dans l'installateur ^(empreintes seulement^) ) else ( echo   Aucun fichier d'agents : installateur sans agents. )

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
