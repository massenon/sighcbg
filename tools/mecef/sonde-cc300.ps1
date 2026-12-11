# SONDE DE LECTURE SEULE du boitier MECeF ELTRADE CC300 (voir docs/architecture/MECEF-CC300-ANALYSE-PROTOCOLE.md).
# N'envoie QUE deux commandes d'etat (C1 et C2). N'ouvre aucune facture, ne modifie aucun reglage du boitier.
# A lancer sur le PC ou le boitier est branche, SIGH ferme (un seul programme a la fois sur le port) :
#   powershell -ExecutionPolicy Bypass -File sonde-cc300.ps1 -Port COM5
# Le resultat est ecrit a l'ecran et dans sonde-cc300-resultat.txt (NIM, IFU et compteurs du boitier : confidentiels, ne pas publier).
param([string]$Port = '', [switch]$SeulementCalculer)
$ErrorActionPreference = 'Stop'

function New-TrameEltrade([byte]$Cmd, [byte[]]$Data, [byte]$Seq) {
  $len = [byte](0x24 + $Data.Length)                      # LEN = 0x24 + longueur de DATA
  $corps = @($len, $Seq, $Cmd) + $Data + @([byte]0x05)
  $somme = 0; foreach ($o in $corps) { $somme += $o }
  $somme = $somme -band 0xFFFF
  $bcc = @(12, 8, 4, 0 | ForEach-Object { [byte](0x30 + (($somme -shr $_) -band 0xF)) })
  [byte[]](@([byte]0x01) + $corps + $bcc + @([byte]0x03))
}
function ConvertTo-Hex([byte[]]$b) { ($b | ForEach-Object { $_.ToString('X2') }) -join ' ' }

if ($SeulementCalculer) {
  # Controle du calcul sans materiel : doit donner 01 24 20 C1 05 30 31 30 3A 03
  ConvertTo-Hex (New-TrameEltrade 0xC1 ([byte[]]@()) 0x20)
  return
}

$ports = [System.IO.Ports.SerialPort]::GetPortNames()
"Ports serie presents : " + ($(if ($ports) { $ports -join ', ' } else { '(aucun)' }))
if (-not $Port) { throw "Indiquer le port : -Port COM5" }
if ($ports -notcontains $Port) { throw "Le port $Port n'existe pas sur ce PC." }

$sortie = @("Sonde CC300 le $(Get-Date -Format 'dd/MM/yyyy HH:mm:ss') sur $Port (115200 8N1)")
$sp = New-Object System.IO.Ports.SerialPort $Port, 115200, 'None', 8, 'One'
$sp.ReadTimeout = 500; $sp.WriteTimeout = 1000
try {
  $sp.Open()
  $seq = 0x20
  foreach ($c in @(@(0xC1, 'C1 etat du boitier'), @(0xC2, 'C2 etat liaison serveur'))) {
    $trame = New-TrameEltrade ([byte]$c[0]) ([byte[]]@()) ([byte]$seq)
    $sortie += ''; $sortie += "ENVOI  $($c[1]) : $(ConvertTo-Hex $trame)"
    $sp.DiscardInBuffer(); $sp.Write($trame, 0, $trame.Length)
    # Delai du protocole : 500 ms, une seule retransmission a l'identique ; SYN (0x16) = patienter.
    $recu = New-Object System.Collections.Generic.List[byte]
    $fin = (Get-Date).AddMilliseconds(3000)
    while ((Get-Date) -lt $fin) {
      if ($sp.BytesToRead -gt 0) {
        $b = New-Object byte[] $sp.BytesToRead; [void]$sp.Read($b, 0, $b.Length); $recu.AddRange($b)
        if ($recu.Contains([byte]0x03)) { break }
        if ($recu.Count -eq 1 -and $recu[0] -eq 0x15) { break }   # NAK
      } else { Start-Sleep -Milliseconds 20 }
    }
    $arr = $recu.ToArray()
    $sortie += "RECU   ($($arr.Length) octets) : $(ConvertTo-Hex $arr)"
    $sortie += "TEXTE  : " + ([Text.Encoding]::ASCII.GetString($arr) -replace '[^\x20-\x7E]', '.')
    if ($arr.Length -eq 0) { $sortie += 'VERDICT : aucune reponse (mauvais port, boitier eteint, ou commande inconnue de ce firmware).' }
    elseif ($arr.Length -eq 1 -and $arr[0] -eq 0x15) { $sortie += 'VERDICT : NAK (le boitier refuse la trame).' }
    elseif ($arr[0] -eq 0x01 -and $arr[-1] -eq 0x03) { $sortie += 'VERDICT : trame reconnue (01 ... 03).' }
    else { $sortie += 'VERDICT : octets recus mais forme inattendue.' }
    $seq++
  }
} finally { if ($sp.IsOpen) { $sp.Close() } }
$sortie | Tee-Object -FilePath (Join-Path (Get-Location) 'sonde-cc300-resultat.txt')
