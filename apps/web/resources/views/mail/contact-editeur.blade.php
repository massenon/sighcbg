Demande envoyée depuis l'écran « Contactez l'éditeur » d'un poste, transmise par le relais.
{{-- Texte brut (aucun rendu HTML) : les valeurs sont écrites telles quelles. --}}

Référence : {!! $c['reference'] !!}
Nature : {!! $c['type'] === 'anomalie' ? 'Anomalie' : 'Message' !!}
Objet : {!! $c['objet'] !!}
@if (! empty($c['module']))
Module : {!! $c['module'] !!}
@endif
Date : {!! $c['date'] !!}
Auteur : {!! $c['auteur'] !!}
Établissement : {!! $c['clinique'] !!}
Logiciel : {!! $c['logiciel'] !!} {!! $c['version'] !!} (poste {!! $c['poste'] !!})

Description :
{!! $c['description'] !!}
@if (! empty($c['etapes']))

Étapes pour reproduire :
{!! $c['etapes'] !!}
@endif
@if (is_array($c['piece'] ?? null))

Pièce jointe : {!! $c['piece']['nom'] !!}
@endif
