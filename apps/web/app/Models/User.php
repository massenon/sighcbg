<?php

namespace App\Models;

// use Illuminate\Contracts\Auth\MustVerifyEmail;
use Database\Factories\UserFactory;
use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;

class User extends Authenticatable
{
    /** @use HasFactory<UserFactory> */
    use HasFactory, Notifiable;

    /** Un compte est superadmin par défaut : le seul chemin de création est la commande `relais:superadmin`. Un compte qui ne l'est pas n'ouvre aucune page du panneau. */
    protected $attributes = ['superadmin' => true];

    /**
     * The attributes that are mass assignable.
     *
     * @var list<string>
     */
    protected $fillable = [
        'name',
        'email',
        'password',
    ];

    /**
     * The attributes that should be hidden for serialization.
     *
     * @var list<string>
     */
    protected $hidden = [
        'password',
        'remember_token',
        'totp_secret',
        'totp_secours',
    ];

    /**
     * Get the attributes that should be cast.
     *
     * @return array<string, string>
     */
    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'superadmin' => 'boolean',
            // Lot K : le secret TOTP est chiffré par APP_KEY ; les codes de secours ne sont gardés que par leur empreinte (liste JSON).
            'totp_secret' => 'encrypted',
            'totp_actif' => 'boolean',
            'totp_secours' => 'array',
            'totp_dernier_pas' => 'integer',
        ];
    }
}
