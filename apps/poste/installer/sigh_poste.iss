; =============================================================================
;  SIGH-CBG Poste : installateur Windows (Inno Setup 6), Clinique Baguidi
;
;  Compile par build_windows.bat, qui passe la version lue dans pubspec.yaml :
;      ISCC.exe /DAppVersion=0.1.0 installer\sigh_poste.iss
;  Produit : build\installer\SIGH_Poste_Setup_<version>.exe
;
;  Installe TOUT le dossier de sortie de `flutter build windows --release`
;  (build\windows\x64\runner\Release\) dans {autopf}\SIGH-CBG. Droits
;  administrateur (decision de la Direction, 05/11/2026, Q3).
;
;  Les DONNEES ne sont JAMAIS dans le dossier d'installation :
;    %LOCALAPPDATA%\SIGHCBG\donnees  (base, magasin, cle de chiffrement, sauvegardes de la mere)
;  (lib/core/dossier_donnees.dart). Une MISE A JOUR (meme AppId) n'y touche jamais.
;
;  DESINSTALLATION (decision de la Direction, 05/11/2026, Q1) :
;    1. une sauvegarde est proposee d'abord (Documents\SIGH-CBG-Sauvegarde-AAAA-MM-JJ_HHMM,
;       jamais supprimee par le desinstallateur) ;
;    2. un avertissement Oui / Non, « Non » par defaut ; Non ANNULE la desinstallation ;
;    3. les donnees ne sont supprimees que sur « Oui » ;
;    4. en mode silencieux (/SILENT, /VERYSILENT), les donnees sont GARDEES.
;  Les exports faits par l'utilisateur (dossier Telechargements) ne sont pas touches.
;
;  CONFIGURATION DE LA CLINIQUE (demandes de la Direction, 24/11/2026, image 161) :
;  une page « Adresse du relais web de la clinique » (vide par defaut, aussi
;  /RELAIS=https://... en silencieux) ecrit {app}\config-clinique.json, que le
;  poste lit au demarrage : la demande d'acces d'un poste neuf part a cette
;  adresse sans rien saisir (lib/core/config_clinique.dart). Vide : le fichier
;  existant est garde (mise a jour) ; aucun n'est cree (premiere installation).
;
;  RESEAU DE LA CLINIQUE (decisions de la Direction du 25/11/2026 : port reglable,
;  pare-feu, demarrage automatique). Page "Role de ce poste" : poste mere ou
;  poste fileul (/MERE=1 en silencieux ; fileul par defaut). Sur un poste MERE :
;    - page "Port du service de la mere" (defaut 9000, de 1024 a 65535,
;      /PORT=N en silencieux), ecrit dans {app}\config-clinique.json (cle port) ;
;    - case "Autoriser les autres postes de la clinique a joindre cette mere"
;      (cochee ; /PAREFEU=0 la decoche) : regle ENTRANTE du pare-feu Windows,
;      TCP sur le port saisi, profil PRIVE seulement, nommee
;      "SIGH-CBG, poste mere (port N)", supprimee a la desinstallation ;
;    - case "Demarrer la mere a l'ouverture de session" (cochee ; /DEMARRAGE=0
;      la decoche) : tache planifiee "SIGH-CBG, poste mere", declenchee a
;      l'ouverture de session du compte qui installe, relancee en cas d'echec
;      (toutes les minutes, 3 fois), qui lance sigh_poste.exe --reduit (fenetre
;      reduite) sans droits d'administration ; supprimee a la desinstallation.
;  Un poste fileul n'a rien a regler : l'adresse de la mere qu'il saisit
;  contient le port (http://ip:port). Si la regle ou la tache ne peut pas etre
;  posee, l'installation CONTINUE et le dit en fin d'installation (et au journal).
; =============================================================================

#ifndef AppVersion
  #define AppVersion "0.1.0"
#endif

#define AppName "SIGH-CBG Poste"
#define AppPublisher "Clinique Baguidi L'As du Cœur"
#define AppExeName "sigh_poste.exe"
#define SetupBaseName "SIGH_Poste_Setup"
#define SourceDir AddBackslash(SourcePath) + "..\build\windows\x64\runner\Release"
#define IconFile AddBackslash(SourcePath) + "..\windows\runner\resources\app_icon.ico"
; Le port du service de la mere par defaut (graine declaree : lib/core/port_mere.dart, portMereParDefaut) et ses bornes.
#define PortMereDefaut "9000"
#define PortMerePlancher 1024
#define PortMerePlafond 65535

#if !FileExists(SourceDir + "\" + AppExeName)
  #error "Executable absent : lancez d'abord flutter build windows --release (build_windows.bat le fait)."
#endif

[Setup]
; Identifiant FIXE de l'application : NE JAMAIS LE CHANGER. C'est lui qui fait
; qu'une nouvelle version REMPLACE l'ancienne au lieu de s'installer a cote.
; Celui de SIGH-CBG est PROPRE a la Clinique Baguidi (06/11/2026, PRD P0-7) et
; differe de celui de SIGH-CBG : les deux logiciels cohabitent sur une machine.
AppId={{8DE5823E-F0D2-40FD-A337-280D6E5BF4D5}
AppName={#AppName}
AppVersion={#AppVersion}
AppVerName={#AppName} {#AppVersion}
AppPublisher={#AppPublisher}
VersionInfoVersion={#AppVersion}
VersionInfoCompany={#AppPublisher}
VersionInfoProductName={#AppName}
DefaultDirName={autopf}\SIGH-CBG
DefaultGroupName=SIGH-CBG
DisableProgramGroupPage=yes
OutputDir=..\build\installer
OutputBaseFilename={#SetupBaseName}_{#AppVersion}
#if FileExists(IconFile)
SetupIconFile={#IconFile}
#endif
UninstallDisplayIcon={app}\{#AppExeName}
UninstallDisplayName={#AppName}
Compression=lzma2
SolidCompression=yes
WizardStyle=modern
; Flutter Windows ne produit que du x64.
ArchitecturesAllowed=x64compatible
ArchitecturesInstallIn64BitMode=x64compatible
PrivilegesRequired=admin
; Une mise a jour ferme l'application ouverte avant de remplacer ses fichiers.
CloseApplications=yes
RestartApplications=no

[Languages]
Name: "french"; MessagesFile: "compiler:Languages\French.isl"

[Tasks]
Name: "desktopicon"; Description: "{cm:CreateDesktopIcon}"; GroupDescription: "{cm:AdditionalIcons}"; Flags: unchecked

[Files]
Source: "{#SourceDir}\*"; DestDir: "{app}"; Flags: ignoreversion recursesubdirs createallsubdirs
; MOTEUR OCR LOCAL (decision de la Direction, 23/11/2026) : Tesseract + donnees de langue fra et eng, sous {app}\ocr\ (le poste le detecte a {app}\ocr\tesseract.exe).
; Le dossier est prepare par tools\ocr\telecharger-tesseract.mjs (jamais dans le depot) ; sans lui, l'installateur est SANS moteur et la lecture des scans reste desactivee (dite a l'ecran).
#define OcrDir AddBackslash(SourcePath) + "ocr"
#if DirExists(OcrDir) && FileExists(OcrDir + "\tesseract.exe")
Source: "{#OcrDir}\*"; DestDir: "{app}\ocr"; Flags: ignoreversion recursesubdirs createallsubdirs
#else
  #pragma message "ATTENTION : installer\ocr\tesseract.exe absent : installateur construit SANS moteur de lecture des scans."
#endif
; GRAINE DE L'INSTALLATION des coordonnees de l'editeur (decision de la Direction, 25/11/2026) : installer\donnees-editeur.json, ecrit par build_windows.bat depuis le fichier
; PRIVE hors depot %USERPROFILE%\.sigh-cbg\couverture.json (jamais dans le depot, ignore par git). Pose a cote de l'executable ; la mere en fait des reglages dates au premier demarrage.
#define GraineEditeur AddBackslash(SourcePath) + "donnees-editeur.json"
#if FileExists(GraineEditeur)
Source: "{#GraineEditeur}"; DestDir: "{app}"; Flags: ignoreversion
#else
  #pragma message "ATTENTION : installer\donnees-editeur.json absent : coordonnees de l'editeur 'A saisir' a l'installation."
#endif

; LES AGENTS ET LEURS COMPTES (decision de la Direction, 25/11/2026) : installer\donnees-agents.json, ecrit par tool\preparer_agents.dart (fichier PRIVE hors depot, ignore par git) ; il ne porte que
; les empreintes des mots de passe, jamais les mots de passe. Pose a cote de l'executable ; la mere l'ecrit une seule fois a son premier demarrage.
#define GraineAgents AddBackslash(SourcePath) + "donnees-agents.json"
#if FileExists(GraineAgents)
Source: "{#GraineAgents}"; DestDir: "{app}"; Flags: ignoreversion
#endif

[Icons]
Name: "{group}\{#AppName}"; Filename: "{app}\{#AppExeName}"
Name: "{group}\{cm:UninstallProgram,{#AppName}}"; Filename: "{uninstallexe}"
Name: "{autodesktop}\{#AppName}"; Filename: "{app}\{#AppExeName}"; Tasks: desktopicon

[Run]
Filename: "{app}\{#AppExeName}"; Description: "{cm:LaunchProgram,{#AppName}}"; Flags: nowait postinstall skipifsilent

[UninstallRun]
; RESEAU (25/11/2026) : la regle du pare-feu et la tache planifiee posees pour un poste mere sont RETIREES a la desinstallation. Les parametres sont
; evalues a l'installation (port saisi) ; retirer une regle ou une tache absente (poste fileul) est sans effet.
Filename: "{sys}\netsh.exe"; Parameters: "advfirewall firewall delete rule name=""{code:NomReglePareFeu}"""; Flags: runhidden
Filename: "{sys}\schtasks.exe"; Parameters: "/Delete /TN ""{code:NomTacheMere}"" /F"; Flags: runhidden

[UninstallDelete]
; La configuration de la clinique ecrite par l'installateur (jamais une donnee de la clinique).
Type: files; Name: "{app}\config-clinique.json"
; Seulement si l'utilisateur a repondu Oui a l'avertissement (SupprimerLesDonnees, pose par InitializeUninstall).
Type: filesandordirs; Name: "{localappdata}\SIGHCBG"; Check: SupprimerLesDonnees

[Code]
var
  SupprimerDonnees: Boolean;
  PageRelais: TInputQueryWizardPage;
  PageRole: TInputOptionWizardPage;
  PagePort: TInputQueryWizardPage;
  PageOptionsMere: TInputOptionWizardPage;
  // Ce qui n'a pas pu etre pose (regle du pare-feu, tache planifiee) : dit en fin d'installation, l'installation continue.
  AvertissementsReseau: String;

// ---------------------------------------------------------------------------
// ADRESSE DU RELAIS WEB DE LA CLINIQUE (24/11/2026) : saisie a l'installation,
// ou /RELAIS=https://... en silencieux ; ecrite dans {app}\config-clinique.json.
// ---------------------------------------------------------------------------
function AdresseRelaisSaisie(): String;
begin
  if Assigned(PageRelais) and not WizardSilent then
    Result := Trim(PageRelais.Values[0])
  else
    Result := Trim(ExpandConstant('{param:RELAIS|}'));
end;

// Vide si l'adresse est acceptable (vide comprise) ; sinon le motif.
function RefusAdresseRelais(const A: String): String;
begin
  Result := '';
  if A = '' then
    Exit;
  if (Pos('"', A) > 0) or (Pos('\', A) > 0) or (Pos(' ', A) > 0) then
    Result := 'L''adresse ne doit contenir ni espace, ni guillemet, ni barre oblique inverse.'
  else if (Copy(Lowercase(A), 1, 8) <> 'https://') and (Copy(Lowercase(A), 1, 7) <> 'http://') then
    Result := 'Saisissez l''adresse complete du relais, https://... (ex. https://relais.exemple.bj).';
end;

// ---------------------------------------------------------------------------
// ROLE, PORT, PARE-FEU, DEMARRAGE AUTOMATIQUE (decisions du 25/11/2026).
// ---------------------------------------------------------------------------
// "mere" avec son accent (le script reste en ASCII : #$00E8 = e accent grave).
function Mere(): String;
begin
  Result := 'm' + #$00E8 + 're';
end;

// Un port acceptable : des chiffres seulement, entre {#PortMerePlancher} et {#PortMerePlafond} (meme regle que portMereLu, lib/core/port_mere.dart).
function PortValide(const V: String): Boolean;
var
  I, N: Integer;
begin
  Result := False;
  if (Length(V) = 0) or (Length(V) > 5) then
    Exit;
  for I := 1 to Length(V) do
    if (V[I] < '0') or (V[I] > '9') then
      Exit;
  N := StrToIntDef(V, -1);
  Result := (N >= {#PortMerePlancher}) and (N <= {#PortMerePlafond});
end;

// Poste mere ? Assistant : la page "Role de ce poste" ; silencieux : /MERE=1.
function EstMere(): Boolean;
begin
  if Assigned(PageRole) and not WizardSilent then
    Result := PageRole.SelectedValueIndex = 0
  else
    Result := Trim(ExpandConstant('{param:MERE|0}')) = '1';
end;

// Le port saisi (assistant) ou passe par /PORT= (silencieux) ; le defaut {#PortMereDefaut} sinon.
function PortSaisi(): String;
begin
  if Assigned(PagePort) and not WizardSilent then
    Result := Trim(PagePort.Values[0])
  else
    Result := Trim(ExpandConstant('{param:PORT|{#PortMereDefaut}}'));
  if Result = '' then
    Result := '{#PortMereDefaut}';
end;

// Regle du pare-feu demandee ? Seulement pour un poste mere (case cochee ; /PAREFEU=0 la refuse en silencieux).
function PareFeuDemande(): Boolean;
begin
  if not EstMere() then
    Result := False
  else if Assigned(PageOptionsMere) and not WizardSilent then
    Result := PageOptionsMere.Values[0]
  else
    Result := Trim(ExpandConstant('{param:PAREFEU|1}')) <> '0';
end;

// Demarrage automatique demande ? Seulement pour un poste mere (case cochee ; /DEMARRAGE=0 le refuse en silencieux).
function DemarrageDemande(): Boolean;
begin
  if not EstMere() then
    Result := False
  else if Assigned(PageOptionsMere) and not WizardSilent then
    Result := PageOptionsMere.Values[1]
  else
    Result := Trim(ExpandConstant('{param:DEMARRAGE|1}')) <> '0';
end;

// "SIGH-CBG, poste mere (port N)" : le nom de la regle, le meme que l'ecran "Reseau local" du logiciel (mrcNomReglePareFeu).
function NomRegleDuPort(const Port: String): String;
begin
  Result := 'SIGH-CBG, poste ' + Mere() + ' (port ' + Port + ')';
end;

function NomReglePareFeu(Param: String): String;
begin
  Result := NomRegleDuPort(PortSaisi());
end;

// "SIGH-CBG, poste mere" : le nom de la tache planifiee.
function NomTacheMere(Param: String): String;
begin
  Result := 'SIGH-CBG, poste ' + Mere();
end;

procedure Avertir(const Texte: String);
begin
  Log('RESEAU : ' + Texte);
  AvertissementsReseau := AvertissementsReseau + '- ' + Texte + #13#10;
end;

// La REGLE ENTRANTE du port de la mere, profil PRIVE seulement. Une regle du meme nom (reinstallation) ou de l'ancien port est d'abord retiree.
procedure PoserReglePareFeu();
var
  Code: Integer;
  Port, Ancien: String;
begin
  Port := PortSaisi();
  Ancien := GetPreviousData('PortMere', '');
  if (Ancien <> '') and (Ancien <> Port) then
    Exec(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall delete rule name="' + NomRegleDuPort(Ancien) + '"', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Exec(ExpandConstant('{sys}\netsh.exe'), 'advfirewall firewall delete rule name="' + NomRegleDuPort(Port) + '"', '', SW_HIDE, ewWaitUntilTerminated, Code);
  if not Exec(ExpandConstant('{sys}\netsh.exe'),
    'advfirewall firewall add rule name="' + NomRegleDuPort(Port) + '" dir=in action=allow protocol=TCP localport=' + Port + ' profile=private',
    '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
    Avertir('la regle du pare-feu Windows (port ' + Port + ', profil Prive) n''a pas pu etre posee (code ' + IntToStr(Code) + '). ' +
      'La poser a la main, en administrateur : netsh advfirewall firewall add rule name="' + NomRegleDuPort(Port) + '" dir=in action=allow protocol=TCP localport=' + Port + ' profile=private');
end;

// Le compte qui ouvrira la session du serveur : celui qui installe (DOMAINE\compte).
function CompteSession(): String;
begin
  Result := GetUserNameString();
  if GetEnv('USERDOMAIN') <> '' then
    Result := GetEnv('USERDOMAIN') + '\' + Result;
end;

// LA TACHE PLANIFIEE "SIGH-CBG, poste mere" : a l'ouverture de session du compte, relancee chaque minute jusqu'a 3 fois en cas d'echec, sans limite de duree,
// sans droits d'administration (RunLevel Limited), qui lance sigh_poste.exe --reduit. Posee par PowerShell (Register-ScheduledTask) ; remplacee si elle existe.
procedure PoserTacheMere();
var
  Code: Integer;
  Commande: String;
begin
  Commande :=
    '$a = New-ScheduledTaskAction -Execute ''' + ExpandConstant('{app}\{#AppExeName}') + ''' -Argument ''--reduit''; ' +
    '$t = New-ScheduledTaskTrigger -AtLogOn -User ''' + CompteSession() + '''; ' +
    '$p = New-ScheduledTaskPrincipal -UserId ''' + CompteSession() + ''' -LogonType Interactive -RunLevel Limited; ' +
    '$s = New-ScheduledTaskSettingsSet -RestartCount 3 -RestartInterval (New-TimeSpan -Minutes 1) -ExecutionTimeLimit (New-TimeSpan -Seconds 0) ' +
    '-AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -StartWhenAvailable -MultipleInstances IgnoreNew; ' +
    'Register-ScheduledTask -TaskName ''' + NomTacheMere('') + ''' -Action $a -Trigger $t -Principal $p -Settings $s -Force | Out-Null';
  if not Exec(ExpandConstant('{sys}\WindowsPowerShell\v1.0\powershell.exe'),
    '-NoProfile -NonInteractive -ExecutionPolicy Bypass -Command "' + Commande + '"',
    '', SW_HIDE, ewWaitUntilTerminated, Code) or (Code <> 0) then
    Avertir('le demarrage automatique de la ' + Mere() + ' (tache planifiee "' + NomTacheMere('') + '") n''a pas pu etre pose (code ' + IntToStr(Code) + '). ' +
      'Voir le manuel de l''administrateur, chapitre "Mettre la clinique en reseau".');
end;

// Les reponses de l'installation precedente reprises par la suivante (mise a jour).
procedure RegisterPreviousData(PreviousDataKey: Integer);
begin
  SetPreviousData(PreviousDataKey, 'Relais', AdresseRelaisSaisie());
  if EstMere() then
  begin
    SetPreviousData(PreviousDataKey, 'Role', 'mere');
    SetPreviousData(PreviousDataKey, 'PortMere', PortSaisi());
  end
  else
  begin
    SetPreviousData(PreviousDataKey, 'Role', 'fileul');
    SetPreviousData(PreviousDataKey, 'PortMere', '');
  end;
end;

// Les pages du poste mere n'apparaissent que pour un poste mere.
function ShouldSkipPage(PageID: Integer): Boolean;
begin
  Result := False;
  if (Assigned(PagePort) and (PageID = PagePort.ID)) or (Assigned(PageOptionsMere) and (PageID = PageOptionsMere.ID)) then
    Result := not EstMere();
end;

procedure InitializeWizard();
begin
  PageRelais := CreateInputQueryPage(wpSelectDir,
    'Adresse du relais web de la clinique',
    'Ou ce poste joindra-t-il la clinique ?',
    'Saisissez l''adresse du relais web de la clinique, donnee par l''administrateur. Un poste neuf y depose sa demande d''acces sans autre saisie. ' +
    'Laissez vide si vous ne la connaissez pas : le poste pourra rejoindre la clinique avec un code d''appairage.');
  PageRelais.Add('Adresse du relais web de la clinique :', False);
  PageRelais.Values[0] := ExpandConstant('{param:RELAIS|}');
  if PageRelais.Values[0] = '' then
    PageRelais.Values[0] := GetPreviousData('Relais', '');

  PageRole := CreateInputOptionPage(PageRelais.ID,
    'Role de ce poste',
    'Ce poste est-il le serveur de la clinique ?',
    'Le poste ' + Mere() + ' s''installe sur UNE seule machine par clinique : le serveur, allume en permanence, a adresse fixe. ' +
    'Tous les autres postes sont des postes fileuls : ils n''ont rien a regler ici.',
    True, False);
  PageRole.Add('Poste ' + Mere() + ' (le serveur de la clinique)');
  PageRole.Add('Poste fileul (tout autre poste)');
  if (GetPreviousData('Role', '') = 'mere') or (Trim(ExpandConstant('{param:MERE|0}')) = '1') then
    PageRole.SelectedValueIndex := 0
  else
    PageRole.SelectedValueIndex := 1;

  PagePort := CreateInputQueryPage(PageRole.ID,
    'Port du service de la ' + Mere(),
    'Sur quel port les autres postes joindront-ils la ' + Mere() + ' ?',
    'Le port par defaut est {#PortMereDefaut} (a valider avec l''administrateur du reseau). Ne le changez que si un autre programme du serveur l''utilise deja. ' +
    'Les postes fileuls saisiront l''adresse de la ' + Mere() + ' avec ce port : http://adresse-du-serveur:port.');
  PagePort.Add('Port (de {#PortMerePlancher} a {#PortMerePlafond}) :', False);
  PagePort.Values[0] := GetPreviousData('PortMere', ExpandConstant('{param:PORT|{#PortMereDefaut}}'));
  if PagePort.Values[0] = '' then
    PagePort.Values[0] := '{#PortMereDefaut}';

  PageOptionsMere := CreateInputOptionPage(PagePort.ID,
    'Reseau du poste ' + Mere(),
    'Que doit preparer l''installation sur ce serveur ?',
    'Ces deux options sont recommandees sur le serveur de la clinique. Decochees, elles se posent plus tard a la main (manuel de l''administrateur, chapitre "Mettre la clinique en reseau").',
    False, False);
  PageOptionsMere.Add('Autoriser les autres postes de la clinique a joindre cette ' + Mere() + ' (regle du pare-feu Windows, reseau Prive seulement)');
  PageOptionsMere.Add('Demarrer la ' + Mere() + ' automatiquement a l''ouverture de session de cette machine (fenetre reduite)');
  PageOptionsMere.Values[0] := True;
  PageOptionsMere.Values[1] := True;
end;

function NextButtonClick(CurPageID: Integer): Boolean;
var
  Refus: String;
begin
  Result := True;
  if Assigned(PageRelais) and (CurPageID = PageRelais.ID) then
  begin
    Refus := RefusAdresseRelais(Trim(PageRelais.Values[0]));
    if Refus <> '' then
    begin
      MsgBox(Refus, mbError, MB_OK);
      Result := False;
    end;
  end;
  // PORT_INVALIDE : meme refus que le logiciel (lib/core/port_mere.dart).
  if Assigned(PagePort) and (CurPageID = PagePort.ID) and not PortValide(Trim(PagePort.Values[0])) then
  begin
    MsgBox('PORT_INVALIDE : saisissez un nombre entre {#PortMerePlancher} et {#PortMerePlafond} (le port par defaut est {#PortMereDefaut}).', mbError, MB_OK);
    Result := False;
  end;
end;

// Ecrit {app}\config-clinique.json : l'adresse du relais (si elle est acceptable) et, sur un poste mere, le port du service (cle port).
// Rien a ecrire (poste fileul sans adresse) : le fichier existant est garde.
procedure EcrireConfigClinique();
var
  A, Json: String;
begin
  A := AdresseRelaisSaisie();
  if RefusAdresseRelais(A) <> '' then
    A := '';
  Json := '';
  if A <> '' then
    Json := '"relais": "' + A + '"';
  if EstMere() and PortValide(PortSaisi()) then
  begin
    if Json <> '' then
      Json := Json + ', ';
    Json := Json + '"port": ' + PortSaisi();
  end;
  if Json = '' then
    Exit;
  SaveStringToFile(ExpandConstant('{app}\config-clinique.json'), '{' + Json + '}', False);
end;

// ---------------------------------------------------------------------------
// SAUVEGARDE OBLIGATOIRE AVANT UNE MISE A JOUR (decision 12, 17/11/2026).
// Une MISE A JOUR (donnees deja presentes) ne s'installe que si le poste a
// ecrit une AUTORISATION recente : « Preparer la mise a jour » (sauvegarde
// verifiee ET export portable verifie de moins de N heures, N = reglage date
// `maj.sauvegardeMaxHeures`). Le fichier est `autorisation-mise-a-jour.txt`
// dans le dossier des donnees (cles `cle=valeur`, dates locales AAAAMMJJHHMMSS,
// meme format que `majTexteAutorisation` du domaine). Une premiere
// installation (aucune donnee) passe sans condition. Le blocage ne se leve que
// dans l'application, par le geste reserve « Lever le blocage d'une mise a
// jour » (motif ecrit, journalise). LIMITE ASSUMEE : le fichier protege contre
// l'OUBLI ; un administrateur de la machine peut le contourner en connaissance
// de cause.
// ---------------------------------------------------------------------------
function DossierDonnees(): String;
begin
  Result := ExpandConstant('{localappdata}\SIGHCBG\donnees');
end;

function DonneesPresentes(): Boolean;
begin
  Result := DirExists(DossierDonnees() + '\magasin') or FileExists(DossierDonnees() + '\mere.db');
end;

// La valeur d'une cle `cle=valeur` dans les lignes du fichier ; vide si absente.
function ValeurDe(const Lignes: TArrayOfString; const Cle: String): String;
var
  I: Integer;
  Prefixe: String;
begin
  Result := '';
  Prefixe := Cle + '=';
  for I := 0 to GetArrayLength(Lignes) - 1 do
    if Copy(Lignes[I], 1, Length(Prefixe)) = Prefixe then
    begin
      Result := Trim(Copy(Lignes[I], Length(Prefixe) + 1, Length(Lignes[I])));
      Exit;
    end;
end;

// Vide si l'installation est autorisee ; sinon le code du refus, nomme (memes codes que le domaine).
function RefusMiseAJour(): String;
var
  Lignes: TArrayOfString;
  Jusqu, Maintenant: String;
begin
  Result := '';
  if not DonneesPresentes() then
    Exit;
  if not LoadStringsFromFile(DossierDonnees() + '\autorisation-mise-a-jour.txt', Lignes) then
  begin
    Result := 'AUTORISATION_ABSENTE';
    Exit;
  end;
  if (GetArrayLength(Lignes) = 0) or (Copy(Lignes[0], 1, 21) <> 'SIGH-AUTORISATION-MAJ') then
  begin
    Result := 'AUTORISATION_ILLISIBLE';
    Exit;
  end;
  Jusqu := ValeurDe(Lignes, 'valable_jusqu_local');
  if Length(Jusqu) <> 14 then
  begin
    Result := 'AUTORISATION_ILLISIBLE';
    Exit;
  end;
  Maintenant := GetDateTimeString('yyyymmddhhnnss', #0, #0);
  if CompareStr(Jusqu, Maintenant) < 0 then
    Result := 'AUTORISATION_EXPIREE';
end;

function InitializeSetup(): Boolean;
var
  Refus: String;
begin
  Result := True;
  // Silencieux : un /PORT= invalide est refuse en le nommant (aucune question possible), jamais remplace en silence.
  if WizardSilent and (Trim(ExpandConstant('{param:MERE|0}')) = '1') and not PortValide(PortSaisi()) then
  begin
    SuppressibleMsgBox('PORT_INVALIDE : /PORT=' + PortSaisi() + ' n''est pas un nombre entre {#PortMerePlancher} et {#PortMerePlafond}. Relancez avec un port valide (defaut {#PortMereDefaut}).', mbError, MB_OK, IDOK);
    Log('PORT_INVALIDE : /PORT=' + PortSaisi());
    Result := False;
    Exit;
  end;
  Refus := RefusMiseAJour();
  if Refus <> '' then
  begin
    // SuppressibleMsgBox : en /VERYSILENT /SUPPRESSMSGBOXES, le refus est journalise et l'installation s'arrete au lieu d'attendre un clic que personne ne fera (constate le 30/11/2026).
    SuppressibleMsgBox(
      'Mise a jour BLOQUEE : ' + Refus + #13#10 + #13#10 +
      'Avant de mettre a jour, ouvrez SIGH-CBG et cliquez "Preparer la mise a jour" : sur un poste fileul, l''utilisateur du poste le fait lui-meme (onglet Parametres, "Parametres de ce poste") ; sur le poste mere, onglet Parametres, "Export, import et mise a jour". Une sauvegarde verifiee et un export portable de moins de quelques heures sont exiges (le delai est un reglage de la clinique).' + #13#10 + #13#10 +
      'En cas de force majeure, un administrateur peut lever le blocage depuis l''application (geste reserve, motif ecrit et journalise).',
      mbError, MB_OK, IDOK);
    Log('Mise a jour BLOQUEE : ' + Refus);
    Result := False;
  end;
end;

// Une autorisation vaut pour UNE mise a jour : elle est retiree une fois l'installation faite.
procedure CurStepChanged(CurStep: TSetupStep);
begin
  if CurStep = ssPostInstall then
  begin
    DeleteFile(DossierDonnees() + '\autorisation-mise-a-jour.txt');
    EcrireConfigClinique();
    // Poste mere : la regle du pare-feu et le demarrage automatique, chacun sur sa case. Un echec n'arrete pas l'installation : il est dit a la fin.
    if PareFeuDemande() then
      PoserReglePareFeu();
    if DemarrageDemande() then
      PoserTacheMere();
  end;
  if (CurStep = ssDone) and (AvertissementsReseau <> '') then
    SuppressibleMsgBox('Installation terminee, avec ces reserves :' + #13#10 + #13#10 + AvertissementsReseau, mbInformation, MB_OK, IDOK);
end;

function SupprimerLesDonnees(): Boolean;
begin
  Result := SupprimerDonnees;
end;

// Copie un dossier (sous-dossiers compris) ; un dossier source absent n'est pas une erreur (rien a sauvegarder).
function CopierDossier(Source, Cible: String): Boolean;
var
  Code: Integer;
begin
  if not DirExists(Source) then
  begin
    Result := True;
    Exit;
  end;
  Result := Exec(ExpandConstant('{cmd}'),
    '/C xcopy "' + Source + '" "' + Cible + '\" /E /I /H /Y /Q', '', SW_HIDE, ewWaitUntilTerminated, Code)
    and (Code = 0);
end;

// Le poste est ferme d'abord (une base ouverte ne se copie pas de facon coherente), puis copie horodatee dans Documents.
function SauvegarderAvantSuppression(var Dossier: String): Boolean;
var
  Code: Integer;
begin
  Exec(ExpandConstant('{sys}\taskkill.exe'), '/F /IM {#AppExeName}', '', SW_HIDE, ewWaitUntilTerminated, Code);
  Dossier := ExpandConstant('{userdocs}\SIGH-CBG-Sauvegarde-') + GetDateTimeString('yyyy/mm/dd_hhnn', '-', #0);
  Result := ForceDirectories(Dossier)
    and CopierDossier(ExpandConstant('{localappdata}\SIGHCBG'), Dossier + '\donnees-du-poste');
end;

// Sauvegarde proposee (Oui par defaut), puis avertissement Oui / Non (Non par defaut). Non ANNULE la desinstallation.
function InitializeUninstall(): Boolean;
var
  Dossier: String;
begin
  Result := True;
  SupprimerDonnees := False;
  // Silencieux : aucune question possible, donc aucune suppression.
  if UninstallSilent then
    Exit;

  if MsgBox(
    'Voulez-vous faire une SAUVEGARDE de ce poste avant de continuer ?' + #13#10 + #13#10 +
    'Elle sera enregistree dans votre dossier Documents (SIGH-CBG-Sauvegarde-...) et ne sera pas supprimee.',
    mbConfirmation, MB_YESNO or MB_DEFBUTTON1) = IDYES then
  begin
    if SauvegarderAvantSuppression(Dossier) then
      MsgBox('Sauvegarde terminee :' + #13#10 + Dossier, mbInformation, MB_OK)
    else if MsgBox(
      'La sauvegarde a echoue (espace disque ou acces refuse).' + #13#10 + #13#10 +
      'Continuer QUAND MEME vers la desinstallation ?',
      mbError, MB_YESNO or MB_DEFBUTTON2) <> IDYES then
    begin
      Result := False;
      Exit;
    end;
  end;

  if MsgBox(
    'Desinstaller {#AppName} supprimera aussi TOUTES les donnees de ce poste :' + #13#10 +
    '  - la base locale (comptes, patients, factures, stocks, comptabilite...)' + #13#10 +
    '  - la cle de chiffrement du poste' + #13#10 +
    '  - la configuration du poste (mode, appairage, adresse de la mere)' + #13#10 +
    '  - les sauvegardes de la mere stockees dans ce dossier' + #13#10 + #13#10 +
    'Les saisies NON ENCORE SYNCHRONISEES seront PERDUES, definitivement. ' +
    'Sur un poste MERE, cette base est la copie de reference de la clinique : les postes fileuls ne la reconstituent pas entierement.' + #13#10 + #13#10 +
    'Cette action est irreversible. Voulez-vous desinstaller et supprimer ces donnees ?' + #13#10 + #13#10 +
    'Oui : tout supprimer.     Non : annuler la desinstallation.',
    mbError, MB_YESNO or MB_DEFBUTTON2) = IDYES then
    SupprimerDonnees := True
  else
    Result := False;
end;
