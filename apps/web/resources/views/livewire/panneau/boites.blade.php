<div>
    @include('livewire.panneau._entete', ['titre' => 'Boîtes aux lettres', 'description' => 'Pour chaque mobile : enveloppes déposées par la mère, enveloppes envoyées par le mobile, rangs, tailles. De même pour chaque poste fileul (ADR-0010), avec ce que l’appareil a relevé, ce que la mère a accusé, les échecs et les renvois.', 'regle' => 'Chaque boîte est une suite contiguë (appareil, sens, rang). Un trou est détecté par le lecteur et bloque l’appareil : le relais ne retire une enveloppe que si la mère l’a accusée et qu’elle a dépassé la rétention (le plancher le dit). Des rangs, des tailles, des dates, des codes de refus : jamais un contenu, un utilisateur ni un rôle.'])
    <div class="grille">
        <div class="carte"><h2>Boîtes</h2><div class="valeur">{{ $total }}</div></div>
        <div class="carte"><h2>Vers les mobiles et les postes (en attente)</h2><div class="valeur">{{ $vers }}</div></div>
        <div class="carte"><h2>Depuis les mobiles et les postes (en attente)</h2><div class="valeur">{{ $depuis }}</div></div>
        <div class="carte"><h2>Échecs de dépôt (7 j)</h2><div class="valeur">{{ $echecs }}</div></div>
    </div>
    <div class="carte">
        <h2>Journal chiffré de la mère</h2>
        @if($journal['nb'] === 0)
            <p class="vide">Aucune enveloppe : la mère n’a encore rien publié dans son journal.</p>
        @else
            <p>{{ $journal['nb'] }} enveloppe(s) · dernier rang {{ $journal['max_n'] }} · {{ \App\Relais\Format::taille($journal['octets']) }} · dernière publication {{ \App\Relais\Format::depuis($journal['dernier']) }}</p>
        @endif
    </div>
    <div class="carte">
        <h2>Boîtes par appareil</h2>
        <div class="filtres">
            <label class="champ"><span>Appareils</span><select wire:model.live="type" aria-label="Type d’appareil">@foreach($types as $k => $l)<option value="{{ $k }}">{{ $l }}</option>@endforeach</select></label>
            <label class="case"><input type="checkbox" wire:model.live="attention"> Seulement en retard, silencieux ou en échec</label>
        </div>
        @if($lignes === [])
            <p class="vide">{{ $total === 0 ? 'Aucune boîte : aucun appareil n’est encore appairé au relais.' : 'Aucune boîte ne correspond au filtre.' }}</p>
        @else
            <div class="table-wrap" tabindex="0"><table>
                <thead><tr>
                    <th>Appareil</th><th>État</th>
                    <th class="num">Vers le mobile : publié par la mère</th><th class="num">Relevé</th><th class="num">Plancher</th><th class="num">En attente</th>
                    <th class="num">Depuis le mobile : dernier rang reçu</th><th class="num">Accusé par la mère</th><th class="num">Plancher</th><th class="num">En attente</th>
                    <th class="num">Renvois (7 j)</th><th>Échecs (7 j)</th><th>Dernier échange</th><th>Plus ancienne</th>
                </tr></thead>
                <tbody>
                @foreach($lignes as $l)
                    <tr wire:key="boite-{{ $l['uuid'] }}">
                        <td>{{ $l['type'] === 'poste' ? 'Poste fileul' : 'Téléphone' }} <code title="{{ $l['uuid'] }}">{{ \Illuminate\Support\Str::limit($l['uuid'], 13, '…') }}</code></td>
                        <td><span class="puce {{ \App\Relais\Synchro\Etat::ton($l['etat']) }}">{{ \App\Relais\Synchro\Etat::libelle($l['etat']) }}</span></td>
                        <td class="num">{{ $l['publie_n'] }}</td><td class="num">{{ $l['releve_n'] }}</td><td class="num">{{ $l['plancher_vers'] }}</td>
                        <td class="num">{{ $l['attente_vers'] }} <small>({{ \App\Relais\Format::taille($l['attente_vers_octets']) }})</small></td>
                        <td class="num">{{ $l['depose_n'] }}</td><td class="num">{{ $l['accuse_mere_n'] }}</td><td class="num">{{ $l['plancher_mere'] }}</td>
                        <td class="num">{{ $l['attente_mere'] }} <small>({{ \App\Relais\Format::taille($l['attente_mere_octets']) }})</small></td>
                        <td class="num">{{ $l['renvois'] }}</td>
                        <td>@if($l['echecs_total'] === 0)aucun @else @foreach($l['echecs'] as $code => $n)@if($n > 0)<span class="puce alerte" title="{{ $code }}">{{ $echecsLibelles[$code] }} : {{ $n }}</span> @endif @endforeach @endif</td>
                        <td>{{ \App\Relais\Format::depuis($l['dernier']) }}</td>
                        <td>{{ \App\Relais\Format::depuis($l['ancienne']) }}</td>
                    </tr>
                @endforeach
                </tbody>
            </table></div>
            <p class="note">Les colonnes « mobile » valent aussi pour un poste fileul. Sens « mère vers appareil » : les quatre premières colonnes de rangs ; sens « appareil vers mère » : les quatre suivantes. « Plus ancienne » : l’enveloppe la plus ancienne encore stockée dans les deux boîtes. Un renvoi est un dépôt reçu deux fois (même identifiant), accepté une seule fois. « Boîte pleine » : l’appareil a déposé alors que sa boîte dépassait le quota ; il redépose seul quand elle se vide.</p>
        @endif
    </div>
</div>
