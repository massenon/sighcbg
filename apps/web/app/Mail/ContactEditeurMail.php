<?php

namespace App\Mail;

use Illuminate\Mail\Mailable;
use Illuminate\Mail\Mailables\Attachment;
use Illuminate\Mail\Mailables\Content;
use Illuminate\Mail\Mailables\Envelope;

/**
 * La demande d'un poste à l'éditeur (11/12/2026) : les renseignements du formulaire en texte, la pièce jointe telle que reçue. Rien n'est gardé par le relais après l'envoi.
 */
class ContactEditeurMail extends Mailable
{
    /** @param  array<string,mixed>  $contact  la demande validée ; [$octets] la pièce décodée, ou null */
    public function __construct(public array $contact, public ?string $octets = null) {}

    public function envelope(): Envelope
    {
        $nature = $this->contact['type'] === 'anomalie' ? 'Anomalie' : 'Message';

        return new Envelope(subject: '['.$this->contact['logiciel'].'] '.$nature.' '.$this->contact['reference'].' : '.$this->contact['objet']);
    }

    public function content(): Content
    {
        return new Content(text: 'mail.contact-editeur', with: ['c' => $this->contact]);
    }

    /** @return array<int,Attachment> */
    public function attachments(): array
    {
        if ($this->octets === null || ! is_array($this->contact['piece'] ?? null)) {
            return [];
        }
        $octets = $this->octets;

        return [Attachment::fromData(fn () => $octets, (string) $this->contact['piece']['nom'])->withMime((string) $this->contact['piece']['mime'])];
    }
}
