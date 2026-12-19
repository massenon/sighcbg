<?php

namespace App\Livewire\Panneau;

use App\Relais\Synchro\Boites as BoitesAppareils;
use Livewire\Attributes\Layout;
use Livewire\Component;

/**
 * Boîtes aux lettres (lot I, ADR-0010) : pour chaque appareil (poste fileul ou téléphone) et chaque sens, les rangs déposé, relevé et accusé, le plancher de nettoyage, l'attente, les
 * échecs de dépôt nommés et les renvois ; le journal chiffré de la mère. Le relais ne voit que (appareil, sens, rang, taille) : jamais un contenu, un utilisateur ni un rôle.
 */
#[Layout('layouts.panneau')]
class Boites extends Component
{
    public string $type = 'tous';

    public bool $attention = false;

    public function render()
    {
        $type = array_key_exists($this->type, BoitesAppareils::TYPES) ? $this->type : 'tous';
        $toutes = BoitesAppareils::parAppareil();
        $lignes = BoitesAppareils::filtrer($toutes, $type, $this->attention);

        return view('livewire.panneau.boites', [
            'lignes' => $lignes,
            'types' => BoitesAppareils::TYPES,
            'echecsLibelles' => BoitesAppareils::ECHECS,
            'journal' => BoitesAppareils::journalMere(),
            'total' => count($toutes),
            'vers' => array_sum(array_column($toutes, 'attente_vers')),
            'depuis' => array_sum(array_column($toutes, 'attente_mere')),
            'echecs' => array_sum(array_column($toutes, 'echecs_total')),
        ]);
    }
}
