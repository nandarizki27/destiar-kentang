<?php

namespace App\Models;

use Illuminate\Database\Eloquent\Factories\HasFactory;
use Illuminate\Database\Eloquent\Relations\BelongsTo;
use Illuminate\Foundation\Auth\User as Authenticatable;
use Illuminate\Notifications\Notifiable;
use Laravel\Sanctum\HasApiTokens;
use Spatie\Permission\Traits\HasRoles;

class User extends Authenticatable
{
    use HasApiTokens, HasFactory, HasRoles, Notifiable;

    protected $guard_name = 'sanctum';

    protected $fillable = [
        'store_id',
        'name',
        'branch_name', 
        'phone',       
        'address',
        'email',
        'password',
        'is_active',
    ];

    protected $hidden = [
        'password',
        'remember_token',
    ];

    protected function casts(): array
    {
        return [
            'email_verified_at' => 'datetime',
            'password' => 'hashed',
            'is_active' => 'boolean',
        ];
    }

    public function store(): BelongsTo
    {
        return $this->belongsTo(Store::class);
    }

    /**
     * Cek apakah user beserta store-nya aktif dan boleh login.
     * Dipisah jadi method eksplisit supaya business rule ini terlihat
     * jelas dan mudah diuji (unit test), bukan tersembunyi di controller.
     */
    public function isEligibleToLogin(): bool
    {
        if (! $this->is_active) {
            return false;
        }

        if ($this->store && ! $this->store->is_active) {
            return false;
        }

        return true;
    }
}
