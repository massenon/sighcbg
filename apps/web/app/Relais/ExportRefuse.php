<?php

namespace App\Relais;

/** Un refus NOMMÉ de l'export ou de sa relecture : un `code`, un `motif` lisible, un `geste` de correction. Jamais le contenu d'une ligne. */
class ExportRefuse extends \RuntimeException
{
    public function __construct(public readonly string $codeNomme, string $motif, public readonly string $geste)
    {
        parent::__construct($motif);
    }

    public function texte(): string
    {
        return $this->codeNomme.' : '.$this->getMessage().'. '.$this->geste;
    }
}
