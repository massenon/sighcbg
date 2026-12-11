<#
.SYNOPSIS
  Engendre les clips de voix livrés de la sonorisation (apps/poste/assets/audio/voix/<code>.wav) par SYNTHÈSE HORS LIGNE.

.DESCRIPTION
  PRD docs/prd/PRD-sonorisation.md (EX-50 à EX-52). Rien n'est téléchargé : la voix est une voix Windows installée (par défaut « Microsoft Hortense Desktop », fr-FR,
  System.Speech) ; ffmpeg (dans le PATH) coupe les silences, normalise le niveau et convertit en WAV 16 bits mono 22,05 kHz.
  C'est une voix de REPLI : un enregistrement humain la remplace en déposant un fichier du même nom (voir le PRD, « Comment enregistrer une vraie voix »),
  puis `-Verifier` contrôle que chaque événement du catalogue a son clip.

  Le catalogue (codes et phrases) est LU dans packages/domaine/lib/src/sonorisation/sonorisation.dart : une seule source. La phrase de bienvenue cite le nom de la clinique pris
  de l'IDENTITÉ du dépôt (packages/domaine/lib/src/impression/identite.dart, champ nomCourt), jamais d'un texte écrit ici.
  Le manifeste (manifeste.json) range, pour chaque clip, la phrase pour laquelle il a été enregistré : le poste ne lit un clip livré que si cette phrase est celle d'aujourd'hui.

.PARAMETER Racine      Racine du dépôt (défaut : deux dossiers au-dessus de ce script).
.PARAMETER Voix        Nom de la voix Windows (défaut : Microsoft Hortense Desktop).
.PARAMETER NomClinique Nom parlé de la clinique (défaut : tiré de l'identité du dépôt).
.PARAMETER Seulement   Codes d'événements à (re)engendrer (défaut : tous).
.PARAMETER Verifier    Ne synthétise rien : contrôle que chaque événement a son clip et que le manifeste est à jour ; code de sortie 1 sinon.
#>
param(
  [string]$Racine = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path,
  [string]$Voix = 'Microsoft Hortense Desktop',
  [string]$NomClinique = '',
  [string[]]$Seulement = @(),
  [switch]$Verifier
)
$ErrorActionPreference = 'Stop'
$catalogue = Join-Path $Racine 'packages\domaine\lib\src\sonorisation\sonorisation.dart'
$identite = Join-Path $Racine 'packages\domaine\lib\src\impression\identite.dart'
$sortie = Join-Path $Racine 'apps\poste\assets\audio\voix'

function Nom-Parle([string]$nom) {
  $petits = @('de', 'du', 'des', 'la', 'le', 'les', 'l', 'd', 'et', 'à', 'au', 'aux')
  $mots = @($nom.Trim() -split '\s+' | Where-Object { $_ })
  $r = for ($i = 0; $i -lt $mots.Count; $i++) {
    $m = $mots[$i]
    if ($i -gt 0 -and $petits -contains $m.ToLower()) { $m.ToLower() }
    elseif ($m.Length -le 1) { $m }
    else { $m.Substring(0, 1).ToUpper() + $m.Substring(1).ToLower() }
  }
  return ($r -join ' ')
}

if (-not $NomClinique) {
  $t = Get-Content -Raw -Encoding UTF8 $identite
  $m = [regex]::Match($t, "'nomCourt':\s*'([^']+)'")
  if (-not $m.Success) { $m = [regex]::Match($t, "'nom':\s*'([^']+)'") }
  if (-not $m.Success) { throw "Nom de la clinique introuvable dans $identite : passer -NomClinique." }
  $NomClinique = Nom-Parle $m.Groups[1].Value
}

$src = Get-Content -Raw -Encoding UTF8 $catalogue
$evenements = foreach ($m in [regex]::Matches($src, "EvenementSonore\('([a-z_0-9]+)',\s*'([^']*)',\s*'([^']*)',\s*'([^']*)'")) {
  [pscustomobject]@{ Code = $m.Groups[1].Value; Libelle = $m.Groups[2].Value; Phrase = ($m.Groups[4].Value -replace '\{\{\s*clinique\s*\}\}', $NomClinique) }
}
if (-not $evenements) { throw "Aucun événement lu dans $catalogue." }
foreach ($e in $evenements) { if ($e.Phrase -match '\{\{') { throw "La phrase de $($e.Code) garde une variable non résolue : $($e.Phrase)" } }
Write-Host "Clinique parlée : $NomClinique ; $(@($evenements).Count) événements."

# La liste des phrases à lire pour un enregistrement humain.
$phrases = [ordered]@{ clinique = $NomClinique; format = 'WAV PCM 16 bits mono 22050 Hz'; phrases = @($evenements | ForEach-Object { [ordered]@{ code = $_.Code; libelle = $_.Libelle; phrase = $_.Phrase } }) }
[IO.File]::WriteAllText((Join-Path $PSScriptRoot 'phrases.json'), ($phrases | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))

if ($Verifier) {
  $manif = Get-Content -Raw -Encoding UTF8 (Join-Path $sortie 'manifeste.json') | ConvertFrom-Json
  $mal = 0
  foreach ($e in $evenements) {
    $f = Join-Path $sortie "$($e.Code).wav"
    if (-not (Test-Path $f)) { Write-Host "MANQUE  $($e.Code).wav"; $mal++; continue }
    if ($manif.clips.$($e.Code) -ne $e.Phrase) { Write-Host "PÉRIMÉ  $($e.Code).wav (phrase du manifeste différente de celle du catalogue : le poste parlera en synthèse)"; $mal++ }
  }
  if ($mal -gt 0) { exit 1 }
  Write-Host "Tous les clips sont présents et à jour."
  exit 0
}

if (-not (Get-Command ffmpeg -ErrorAction SilentlyContinue)) { throw 'ffmpeg est introuvable dans le PATH.' }
Add-Type -AssemblyName System.Speech
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$noms = $s.GetInstalledVoices() | ForEach-Object { $_.VoiceInfo.Name }
if ($noms -notcontains $Voix) { throw "Voix « $Voix » non installée. Voix disponibles : $($noms -join ', ')" }
$s.SelectVoice($Voix)
$s.Rate = -1
New-Item -ItemType Directory -Force $sortie | Out-Null
$tmp = Join-Path ([IO.Path]::GetTempPath()) 'sigh-voix'
New-Item -ItemType Directory -Force $tmp | Out-Null
$fmt = New-Object System.Speech.AudioFormat.SpeechAudioFormatInfo(22050, [System.Speech.AudioFormat.AudioBitsPerSample]::Sixteen, [System.Speech.AudioFormat.AudioChannel]::Mono)

$manifPath = Join-Path $sortie 'manifeste.json'
$clips = [ordered]@{}
if (Test-Path $manifPath) { (Get-Content -Raw -Encoding UTF8 $manifPath | ConvertFrom-Json).clips.PSObject.Properties | ForEach-Object { $clips[$_.Name] = $_.Value } }
foreach ($e in $evenements) {
  if ($Seulement.Count -gt 0 -and $Seulement -notcontains $e.Code) { continue }
  $brut = Join-Path $tmp "$($e.Code).brut.wav"
  $final = Join-Path $sortie "$($e.Code).wav"
  $s.SetOutputToWaveFile($brut, $fmt)
  $s.Speak($e.Phrase)
  $s.SetOutputToNull()
  # Silences de début et de fin coupés, niveau normalisé, puis un souffle de 0,15 s en tête (le périphérique audio se réveille) ; WAV 16 bits mono 22,05 kHz.
  & ffmpeg -y -loglevel error -i $brut -af 'silenceremove=start_periods=1:start_threshold=-50dB:stop_periods=1:stop_threshold=-50dB:stop_duration=0.3,loudnorm=I=-18:TP=-2:LRA=7,adelay=150|150' -ac 1 -ar 22050 -c:a pcm_s16le $final
  if ($LASTEXITCODE -ne 0) { throw "ffmpeg a échoué pour $($e.Code)." }
  Remove-Item $brut -Force
  $clips[$e.Code] = $e.Phrase
  Write-Host ("  {0,-28} {1,6} Ko  {2}" -f $e.Code, [math]::Round((Get-Item $final).Length / 1KB, 1), $e.Phrase)
}
$s.Dispose()
$manif = [ordered]@{
  _doc = 'Voix de synthèse de REPLI (hors ligne). Un enregistrement humain la remplace (même nom de fichier) ; la phrase ci-dessous est celle pour laquelle le clip a été enregistré : le poste ne lit le clip que si elle est celle de l''événement aujourd''hui.'
  voix = $Voix
  genere = (Get-Date).ToString('yyyy-MM-dd')
  identite = $NomClinique
  format = 'WAV PCM 16 bits mono 22050 Hz'
  clips = $clips
}
[IO.File]::WriteAllText($manifPath, ($manif | ConvertTo-Json -Depth 5), (New-Object System.Text.UTF8Encoding($false)))
Write-Host "Terminé : $sortie"
