<div>
    @include('livewire.panneau._entete', ['titre' => 'Codes d’appairage', 'description' => 'Codes à usage unique créés par la mère : ils expirent, ne servent qu’une fois, ne sont jamais conservés en clair. Pour les postes fileuls comme pour les téléphones.', 'regle' => 'Les codes se créent à la console de la mère ; le relais les lit et peut en couper un d’urgence. Le relais ne stocke que l’empreinte d’un code, et le profil et la fonction que la mère y a attachés, à titre d’étiquette : jamais l’utilisateur ni le rôle. Un code utilisé, échu ou coupé est refusé.'])
    @if($message)<p class="message" role="status">{{ $message }}</p>@endif
    <div class="grille">
        <div class="carte"><h2>Codes valides</h2><div class="valeur">{{ $valides }}</div></div>
        <div class="carte"><h2>Utilisés (30 j)</h2><div class="valeur">{{ $utilises }}</div></div>
        <div class="carte"><h2>Expirés</h2><div class="valeur">{{ $expires }}</div></div>
        <div class="carte"><h2>Coupés</h2><div class="valeur">{{ $coupes }}</div></div>
    </div>
    <div class="carte">
        <h2>Codes</h2>
        <div class="filtres">
            <label class="champ"><span>État</span><select wire:model.live="etat" aria-label="État du code">@foreach($etats as $k => $l)<option value="{{ $k }}">{{ $l }}</option>@endforeach</select></label>
            <label class="champ"><span>Destiné à</span><select wire:model.live="type" aria-label="Type d’appareil">@foreach($types as $k => $l)<option value="{{ $k }}">{{ $l }}</option>@endforeach</select></label>
        </div>
        @if($codes->isEmpty())
            <p class="vide">{{ $total === 0 ? 'Aucun code déclaré : les codes se créent à la console de la mère.' : 'Aucun code ne correspond au filtre.' }}</p>
        @else
            <div class="table-wrap" tabindex="0"><table>
                <thead><tr><th>Empreinte</th><th>Destiné à</th><th>Créé</th><th>Expire</th><th>Utilisé</th><th>État</th><th></th></tr></thead>
                <tbody>
                @foreach($codes as $c)
                    <tr wire:key="code-{{ $c->hash }}">
                        <td><code>{{ substr($c->hash, 0, 4) }}…{{ substr($c->hash, -4) }}</code></td>
                        <td>{{ $c->type === 'poste' ? 'Poste fileul' : ($c->profil ? ($c->profil === 'reception' ? 'Réception de secours' : 'Soignant'.($c->fonction ? ' · '.str_replace('_', ' ', $c->fonction) : '')) : 'non précisé') }}</td>
                        <td>{{ $c->cree ? \App\Relais\Format::depuis((int) $c->cree) : 'avant le suivi' }}</td>
                        <td>{{ $c->expire_le ? \App\Relais\Format::date((int) $c->expire_le) : 'avant la règle d’expiration' }}</td>
                        <td>{{ $c->utilise_le ? \App\Relais\Format::depuis((int) $c->utilise_le) : '' }}</td>
                        <td><span class="puce {{ ['utilise' => 'ok', 'valide' => 'attention', 'expire' => 'alerte', 'coupe' => 'alerte'][$c->etat] }}">{{ ['utilise' => 'Utilisé', 'valide' => 'Valide', 'expire' => 'Expiré', 'coupe' => 'Coupé'][$c->etat] }}</span></td>
                        <td>@if($c->etat === 'valide')<button class="btn danger" wire:click="couper('{{ $c->hash }}')" wire:confirm="Couper ce code ? Il sera refusé à l’appairage.">Couper</button>@endif</td>
                    </tr>
                @endforeach
                </tbody>
            </table></div>
        @endif
    </div>
</div>
