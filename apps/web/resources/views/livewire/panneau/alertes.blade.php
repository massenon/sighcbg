<div>
    @include('livewire.panneau._entete', ['titre' => 'Alertes et notifications', 'description' => 'Règles d’alerte du relais et canaux de notification du superadmin (courriel).', 'regle' => 'Une alerte porte un type, un appareil, une heure, jamais un contenu métier. Le courriel du superadmin ne contient aucun nom de patient.'])
    @if($message)<p class="message" role="status">{{ $message }}</p>@endif
    <div class="carte">
        <h2>Règles</h2>
        <div class="table-wrap" tabindex="0"><table>
            <thead><tr><th>Alerte</th><th>Seuil</th><th>Canal</th><th>Active</th></tr></thead>
            <tbody>
            @foreach($regles as $r)
                <tr><td>{{ $r['libelle'] }}</td><td>{{ \App\Livewire\Panneau\Alertes::seuil($r['type']) }}</td><td>{{ $r['canal'] }}</td>
                    <td><span class="puce {{ $r['active'] ? 'ok' : 'attention' }}">{{ $r['active'] ? 'Oui' : 'Non' }}</span></td></tr>
            @endforeach
            </tbody>
        </table></div>
    </div>
    <div class="carte">
        <h2>Silences par poste</h2>
        <p class="note">Un poste fileul, un téléphone ou la mère qui ne donne plus signe au relais au-delà du délai réglé pour son type ouvre une ligne ici ; la tâche planifiée (cron) la calcule chaque minute et la ferme d’elle-même au retour de l’appareil. La mère la relève et prévient à sa cloche les rôles qui gèrent l’appairage.</p>
        @if($silences === [])
            <p><span class="puce ok">Aucun appareil silencieux</span></p>
        @else
            <div class="table-wrap" tabindex="0"><table>
                <thead><tr><th>Appareil</th><th>Type</th><th>Dernier signe</th><th>Délai</th><th>Silencieux depuis</th></tr></thead>
                <tbody>
                @foreach($silences as $s)
                    <tr><td><code title="{{ $s['appareil'] }}">{{ \Illuminate\Support\Str::limit($s['appareil'], 13, '…') }}</code></td>
                        <td>{{ \App\Relais\Synchro\Silences::LIBELLES_TYPE[$s['type']] ?? $s['type'] }}</td>
                        <td>{{ $s['dernier_signe'] ? \App\Relais\Format::date($s['dernier_signe']) : 'jamais' }}</td>
                        <td>{{ $s['seuil_min'] }} min</td>
                        <td><span class="puce alerte">{{ \App\Relais\Format::date($s['debut']) }}</span></td></tr>
                @endforeach
                </tbody>
            </table></div>
        @endif
        <h3>Délais (réglages datés)</h3>
        <div class="table-wrap" tabindex="0"><table>
            <thead><tr><th>Type</th><th>En vigueur</th><th>Défaut (à valider)</th><th>Bornes</th><th>Versions</th></tr></thead>
            <tbody>
            @foreach($typesSilence as $t)
                <tr><td>{{ $t['libelle'] }}</td><td>{{ $t['en_vigueur'] }} min</td><td>{{ $t['defaut'] }} min</td><td>{{ $t['min'] }} à {{ $t['max'] }} min</td>
                    <td>@forelse($t['versions'] as $v){{ $v['minutes'] }} min à partir du {{ $v['depuis'] }}@if(! $loop->last) ; @endif @empty aucune (défaut) @endforelse</td></tr>
            @endforeach
            </tbody>
        </table></div>
        <form wire:submit="poserSilence" class="champs">
            <label class="champ"><span>Type d’appareil</span><select wire:model="silenceType" aria-label="Type d’appareil">@foreach($typesSilence as $k => $t)<option value="{{ $k }}">{{ $t['libelle'] }}</option>@endforeach</select></label>
            <label class="champ"><span>Délai (minutes)</span><input type="text" inputmode="numeric" wire:model="silenceMinutes" aria-label="Délai en minutes"></label>
            <label class="champ"><span>À partir du (AAAA-MM-JJ, vide : aujourd’hui)</span><input type="text" wire:model="silenceDepuis" aria-label="Date d’effet"></label>
            <div class="actions"><button type="submit" class="btn">Enregistrer une nouvelle version</button></div>
        </form>
        @foreach($refusSilence as $r)<p class="message" role="alert">{{ $r['motif'] }} {{ $r['geste'] }}</p>@endforeach
    </div>
    <p class="actions"><button class="btn" type="button" wire:click="tester">Envoyer un courriel de test</button></p>
    <p class="note">Les seuils du battement, du disque et du cron se règlent dans le fichier .env du relais ; ceux de la synchronisation (fileul, mobile, boîte aux lettres), enregistrés en base, dans « Paramètres du relais ». Les alertes levées se lisent au tableau de bord.</p>
</div>
