<?php

namespace Tests\Feature;

use Illuminate\Foundation\Testing\RefreshDatabase;
use Tests\Feature\Concerns\CreatesTestData;
use Tests\TestCase;

class AuthTest extends TestCase
{
    use CreatesTestData, RefreshDatabase;

    public function test_user_can_login_with_correct_credentials(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();

        $response = $this->postJson('/api/v1/auth/login', [
            'email' => $owner->email,
            'password' => 'password123',
        ]);

        $response->assertOk()
            ->assertJsonStructure(['data' => ['user', 'token']]);
    }

    public function test_login_fails_with_wrong_password(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();

        $response = $this->postJson('/api/v1/auth/login', [
            'email' => $owner->email,
            'password' => 'password-salah',
        ]);

        $response->assertStatus(422);
    }

    public function test_inactive_user_cannot_login_even_with_correct_password(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();
        $owner->update(['is_active' => false]);

        $response = $this->postJson('/api/v1/auth/login', [
            'email' => $owner->email,
            'password' => 'password123',
        ]);

        // AccountInactiveException -> 403, bukan 422 (beda semantik dari
        // kredensial salah - lihat AuthService::login())
        $response->assertStatus(403);
    }

    public function test_login_error_message_is_identical_for_unknown_email_and_wrong_password(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();

        $wrongPassword = $this->postJson('/api/v1/auth/login', [
            'email' => $owner->email,
            'password' => 'salah',
        ]);

        $unknownEmail = $this->postJson('/api/v1/auth/login', [
            'email' => 'tidak-ada@test.local',
            'password' => 'salah',
        ]);

        // Mencegah user enumeration: pesan error harus sama persis.
        $this->assertSame(
            $wrongPassword->json('errors.email.0'),
            $unknownEmail->json('errors.email.0'),
        );
    }

    public function test_authenticated_user_can_logout(): void
    {
        ['owner' => $owner] = $this->createStoreWithUsers();
        $token = $this->tokenFor($owner);
        $tokenId = explode('|', $token)[0];

        $response = $this->withHeader('Authorization', "Bearer {$token}")
            ->postJson('/api/v1/auth/logout');

        $response->assertOk();

        // Assert langsung ke database (bukan request HTTP kedua) - lebih
        // robust karena tidak terpengaruh cache guard Laravel yang muncul
        // saat 2 request dalam 1 test method berbagi container yang sama
        // (RequestGuard meng-cache hasil resolusi user, jadi request kedua
        // di test yang sama tidak selalu re-check token ke database).
        $this->assertDatabaseMissing('personal_access_tokens', ['id' => $tokenId]);
    }
}
