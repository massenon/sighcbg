<?php

namespace App\Relais;

/*
| COORDONNÉES DE L'ÉDITEUR ET DE LA MAÎTRISE D'ŒUVRE affichées au pied du panneau (décision de la Direction du 25/11/2026 : dans le relais, jamais dans git).
| Elles ne sont écrites NULLE PART dans le code : le paquet de déploiement les dépose dans storage/app/editeur.json (graine écrite hors du dépôt par
| tools/baguidi/preparer-paquet-relais.mjs depuis le fichier privé de la machine de construction ; même format que la graine du poste :
| clés `editeur`, `editeurAdditionnel`, `maitriseOeuvre`). Sans le fichier, ou s'il est illisible : rien ne s'affiche (null), jamais une valeur par défaut.
| Simple lecture d'un fichier : aucune règle de gestion, aucune donnée de santé.
*/
final class GraineEditeur
{
    public static function chemin(): string
    {
        return (string) config('identite.graine_editeur');
    }

    /**
     * La graine normalisée, ou null sans fichier exploitable.
     *
     * @return array{editeur: ?array{titre: string, nom: string, fonction: string, telephones: list<string>, courriels: list<string>}, editeurAdditionnel: ?array{titre: string, nom: string}, maitriseOeuvre: ?array{titre: string, nom: string, description: string, projet: string}}|null
     */
    public static function lire(?string $chemin = null): ?array
    {
        $f = $chemin ?? self::chemin();
        if ($f === '' || ! is_file($f)) {
            return null;
        }
        $d = json_decode((string) file_get_contents($f), true);
        if (! is_array($d)) {
            return null;
        }
        $texte = fn ($v): string => is_string($v) ? trim($v) : '';
        $liste = fn ($v): array => is_array($v) ? array_values(array_filter(array_map($texte, $v), fn ($x) => $x !== '')) : [];

        $e = is_array($d['editeur'] ?? null) ? $d['editeur'] : [];
        $a = is_array($d['editeurAdditionnel'] ?? null) ? $d['editeurAdditionnel'] : [];
        $m = is_array($d['maitriseOeuvre'] ?? null) ? $d['maitriseOeuvre'] : [];

        $editeur = $texte($e['nom'] ?? null) === '' ? null : [
            'titre' => $texte($e['titre'] ?? null) ?: 'ÉDITEUR',
            'nom' => $texte($e['nom']),
            'fonction' => $texte($e['fonction'] ?? null),
            'telephones' => $liste($e['telephones'] ?? null),
            'courriels' => $liste($e['courriels'] ?? null),
        ];
        $additionnel = $texte($a['nom'] ?? null) === '' ? null : [
            'titre' => $texte($a['titre'] ?? null) ?: 'ÉDITEUR',
            'nom' => $texte($a['nom']),
        ];
        $moe = $texte($m['nom'] ?? null) === '' ? null : [
            'titre' => $texte($m['titre'] ?? null) ?: 'MAÎTRISE D’ŒUVRE',
            'nom' => $texte($m['nom']),
            'description' => $texte($m['description'] ?? null),
            'projet' => $texte($m['projet'] ?? null),
        ];
        if ($editeur === null && $additionnel === null && $moe === null) {
            return null;
        }

        return ['editeur' => $editeur, 'editeurAdditionnel' => $additionnel, 'maitriseOeuvre' => $moe];
    }
}
