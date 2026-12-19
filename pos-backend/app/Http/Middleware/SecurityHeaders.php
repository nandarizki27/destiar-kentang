<?php

namespace App\Http\Middleware;

use Closure;
use Illuminate\Http\Request;
use Symfony\Component\HttpFoundation\Response;

/**
 * Menambahkan HTTP security headers standar ke setiap response.
 * Header-header ini mencegah kelas serangan umum di level browser:
 * - X-Content-Type-Options: cegah browser "menebak" tipe konten (MIME sniffing)
 * - X-Frame-Options: cegah response di-embed via <iframe> (clickjacking)
 * - Referrer-Policy: batasi informasi referrer yang dikirim ke situs lain
 * - Permissions-Policy: nonaktifkan API browser sensitif yang tidak dipakai API kita
 */
class SecurityHeaders
{
    public function handle(Request $request, Closure $next): Response
    {
        $response = $next($request);

        $response->headers->set('X-Content-Type-Options', 'nosniff');
        $response->headers->set('X-Frame-Options', 'DENY');
        $response->headers->set('Referrer-Policy', 'strict-origin-when-cross-origin');
        $response->headers->set('Permissions-Policy', 'geolocation=(), microphone=(), camera=()');

        return $response;
    }
}
