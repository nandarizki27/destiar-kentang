<?php

namespace App\Http\Controllers;

use Illuminate\Support\Facades\Storage;

class ProductImageController extends Controller
{
    /**
     * Serve gambar produk langsung lewat Laravel (bukan file statis via
     * symlink) - menghindari 2 masalah sekaligus:
     * 1. Symlink Windows yang sering gagal/403.
     * 2. CORS - file statis tidak pernah lewat middleware Laravel, jadi
     *    tidak pernah dapat header Access-Control-Allow-Origin.
     */
    public function show(string $filename)
    {
        // Cegah path traversal - basename() buang semua "../" dkk,
        // cuma ambil nama file-nya saja.
        $safeFilename = basename($filename);
        $path = "products/{$safeFilename}";

        $disk = Storage::disk(config('pos.upload.product_image_disk'));

        if (! $disk->exists($path)) {
            abort(404);
        }

        return response($disk->get($path), 200)
            ->header('Content-Type', $disk->mimeType($path))
            ->header('Access-Control-Allow-Origin', '*')
            ->header('Cache-Control', 'public, max-age=86400');
    }
}