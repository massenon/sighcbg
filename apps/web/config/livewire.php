<?php

/*
 * Lot K (consignes de sécurité du 24/11/2026) : Livewire sert la version « CSP » de son Alpine, qui n'évalue AUCUNE expression par `eval`/`new Function` ; la CSP du relais
 * (config/relais.php, `csp`) n'a donc plus besoin de 'unsafe-eval'. Les expressions des vues restent simples (propriétés, appels de méthode) : la version CSP refuse
 * l'accès aux objets globaux (Math, window, document). Les autres réglages de Livewire gardent leur valeur par défaut (fusion avec la configuration du paquet).
 */
return [
    'csp_safe' => (bool) env('LIVEWIRE_CSP_SAFE', true),
];
