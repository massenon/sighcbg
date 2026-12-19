<div>
    @include('livewire.panneau._entete', ['titre' => 'Double authentification', 'description' => 'Second facteur du compte connecté : un code à six chiffres de l’application d’authentification du téléphone, après le mot de passe.', 'regle' => 'Aucun service externe : le secret est engendré ici et conservé chiffré par la clé de l’application. Les codes de secours ne servent qu’une fois et ne sont gardés que par leur empreinte. Activation, désactivation, codes refusés et codes de secours utilisés sont inscrits au journal d’audit.'])
    @if($message)<p class="message" role="status">{{ $message }}</p>@endif
    @if($obligatoire && ! $actif)<p class="message" role="alert">La double authentification est obligatoire sur ce relais : l’activer pour ouvrir les autres pages du panneau.</p>@endif

    @if($codesMontres !== [])
        <div class="carte">
            <h2>Codes de secours</h2>
            <p class="note">Chacun ne sert qu’une fois, à la place du code du téléphone. Les recopier et les ranger hors de l’ordinateur : ils ne seront plus montrés.</p>
            <ul class="codes-secours">@foreach($codesMontres as $c)<li><code>{{ $c }}</code></li>@endforeach</ul>
        </div>
    @endif

    <div class="carte">
        <h2>État</h2>
        @if($actif)
            <p><span class="puce ok">Active</span> depuis {{ $activeLe ? \App\Relais\Format::date($activeLe) : 'une date non notée' }} · {{ $restants }} code(s) de secours restant(s)</p>
            <form wire:submit="nouveauxCodes" class="champs">
                <label class="champ"><span>Code actuel (téléphone ou secours)</span><input type="text" inputmode="numeric" autocomplete="one-time-code" wire:model="code" aria-label="Code actuel"></label>
                <div class="actions">
                    <button type="submit" class="btn secondaire">Nouveaux codes de secours</button>
                    <button type="button" class="btn danger" wire:click="desactiver" wire:confirm="Désactiver la double authentification de ce compte ?">Désactiver</button>
                </div>
            </form>
        @elseif(! $enAttente)
            <p><span class="puce attention">Inactive</span></p>
            <div class="actions"><button type="button" class="btn" wire:click="commencer">Activer la double authentification</button></div>
        @else
            <ol class="etapes">
                <li>Dans l’application d’authentification du téléphone, ajouter un compte « par clé de configuration » (type : basé sur l’heure).</li>
                <li>Scanner le code QR ci-dessous, ou saisir la clé (les espaces ne comptent pas). Les applications qui lisent un lien acceptent aussi le lien de configuration.</li>
                <li>Saisir le code à six chiffres que l’application affiche, puis « Confirmer ».</li>
            </ol>
            <p>Clé de configuration : <code class="cle-totp">{{ $cle }}</code></p>
            <details><summary>Lien de configuration</summary><code class="lien-totp">{{ $lien }}</code></details>
            @if($qr)<figure class="qr-totp">{!! $qr !!}<figcaption class="note">Code QR du lien de configuration : le scanner avec l’application d’authentification, ou saisir la clé à la main. Dessiné par le relais lui-même, sans service externe.</figcaption></figure>@endif
            <form wire:submit="activer" class="champs">
                <label class="champ"><span>Code du téléphone</span><input type="text" inputmode="numeric" autocomplete="one-time-code" wire:model="code" aria-label="Code du téléphone"></label>
                <div class="actions"><button type="submit" class="btn">Confirmer</button></div>
            </form>
        @endif
    </div>
    <p class="note">Téléphone perdu et plus aucun code de secours : déposer un fichier de réinitialisation sur le serveur (guide de déploiement, « Double authentification : secours »). La tâche planifiée le lit, désactive la double authentification du compte, efface le fichier et l’inscrit au journal.</p>
</div>
