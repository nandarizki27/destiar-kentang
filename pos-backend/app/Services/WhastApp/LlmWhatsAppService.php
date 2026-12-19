<?php

namespace App\Services\WhastApp;

use App\Models\CashierSession;
use App\Models\Product;
use App\Models\Promotion;
use App\Models\Store;
use App\Models\User;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;

class LlmWhatsAppService
{
    protected string $apiKey;

    protected array $fallbackModels = [
        'gemini-2.5-flash',
        'gemini-2.0-flash',
    ];

    public function __construct()
    {
        $this->apiKey = $this->readEnvValue('GEMINI_API_KEY');
        $customModel  = $this->readEnvValue('GEMINI_MODEL');

        if (!empty($customModel) && !str_contains($customModel, '3.8') && !in_array($customModel, $this->fallbackModels)) {
            array_unshift($this->fallbackModels, $customModel);
        }
    }

    /**
     * Mengecek status operasional toko secara real-time berdasarkan Sesi Kasir aktif & Detail Promo
     * (Membedakan apakah promo berlaku untuk produk tertentu atau semua produk)
     */
    public function getStoreOperationalContext(Store $store): array
    {
        $isSessionOpen = CashierSession::where('store_id', $store->id)
            ->where(function ($q) {
                $q->where('status', 'open')->orWhereNull('closed_at');
            })
            ->exists();

        $allProducts = Product::where('store_id', $store->id)->pluck('name', 'id');

        $activePromos = Promotion::where('store_id', $store->id)
            ->where('is_active', true)
            ->get()
            ->map(function ($p) use ($allProducts) {
                $val = $p->type === 'percentage'
                    ? "{$p->value}%"
                    : 'Rp ' . number_format((int) $p->value, 0, ',', '.');
                $min = $p->min_purchase
                    ? ' (min. belanja Rp ' . number_format((int) $p->min_purchase, 0, ',', '.') . ')'
                    : '';

                // Cek apakah promosi terikat ke produk tertentu atau berlaku untuk semua produk
                $scopeLabel = 'Berlaku untuk SEMUA PRODUK';
                if (!empty($p->product_id) && isset($allProducts[$p->product_id])) {
                    $scopeLabel = 'Khusus produk ' . $allProducts[$p->product_id];
                } elseif (!empty($p->applicable_products) && is_array($p->applicable_products)) {
                    $names = collect($p->applicable_products)
                        ->map(fn($id) => $allProducts[$id] ?? null)
                        ->filter()
                        ->values()
                        ->all();
                    if (!empty($names)) {
                        $scopeLabel = 'Khusus produk: ' . implode(', ', $names);
                    }
                }

                return "{$p->name} — Diskon {$val}{$min} [{$scopeLabel}]";
            })
            ->values()
            ->all();

        return [
            'is_open'       => $isSessionOpen,
            'status_text'   => $isSessionOpen ? 'sudah buka' : 'masih tutup',
            'address'       => $store->address ?? 'alamat toko belum diatur',
            'has_promo'     => !empty($activePromos),
            'promo_list'    => $activePromos,
            'promo_summary' => !empty($activePromos)
                ? 'Saat ini sedang ada promo menarik Kak: ' . implode(' | ', $activePromos) . '.'
                : 'Mohon maaf Kak, untuk saat ini masih belum ada promo yang sedang berlangsung.',
        ];
    }

    /**
     * Memproses pesan dari Owner untuk:
     * 1. Permintaan laporan penjualan (Harian, 7 Hari, Custom, Filter Kasir)
     * 2. Opsi unduh laporan ke PDF atau Excel
     * 3. Cek stok produk yang menipis & Tambah stok produk global (untuk semua cabang)
     * 4. Obrolan di luar topik tetapi tetap nyambung dengan riwayat chat
     */
    public function processOwnerReport(User $owner, Store $store, string $message, array $chatHistory = []): array
    {
        $cashiers = User::role('cashier')->where('store_id', $owner->store_id)->get(['id', 'name']);

        $products = Product::where('store_id', $store->id)
            ->with('stock')
            ->get()
            ->map(function ($product) {
                return [
                    'id'    => $product->id,
                    'name'  => $product->name,
                    'price' => (int) $product->price,
                    'stock' => $product->stock ? (int) $product->stock->quantity : 0,
                ];
            })
            ->values();

        $systemPrompt = "Anda adalah asisten AI manajer operasional & keuangan untuk toko '{$store->name}'.\n"
            . "Anda HANYA berbicara dengan Owner toko ({$owner->name}).\n"
            . "Tanggal hari ini adalah: " . now()->toDateString() . ".\n"
            . "Daftar kasir di toko ini: " . json_encode($cashiers) . ".\n"
            . "Daftar produk & stok global saat ini (berlaku untuk semua cabang): " . json_encode($products) . ".\n\n"
            . "ATURAN KUALITAS PERCAKAPAN & KONTEKS:\n"
            . "1. Perhatikan RIWAYAT PERCAKAPAN sebelumnya agar obrolan selalu nyambung.\n"
            . "2. Jika di pesan sebelumnya Owner baru saja meminta laporan tertentu, lalu di pesan ini Owner hanya mengetik singkat seperti 'Download PDF', 'Minta Excel-nya', atau 'Cetak PDF', tetapkan intent sebagai 'report_query', pertahankan filter periode/kasir dari konteks percakapan sebelumnya, dan isi 'export_format' dengan 'pdf' atau 'excel'.\n"
            . "3. Jika Owner bertanya hal di luar topik (misal tanya kabar, cuaca, atau fitur yang tidak ada), jawab dengan sopan, cerdas, dan nyambung di 'reply_summary', lalu ingatkan bahwa Anda siap membantu cek laporan penjualan (PDF/Excel) serta manajemen stok produk global.\n\n"
            . "ATURAN INTENT:\n"
            . "- 'report_query': Jika Owner meminta laporan penjualan/omzet/transaksi (harian/today, 7 hari terakhir/7_days, atau rentang tanggal custom, baik semua kasir maupun filter kasir tertentu) ATAU meminta download PDF/Excel.\n"
            . "- 'check_low_stock': Jika Owner menanyakan stok produk yang menipis/hampir habis atau meminta info sisa stok.\n"
            . "- 'restock_product': Jika Owner memerintahkan penambahan stok produk (contoh: 'Tambah stok Kopi Susu 50', 'Isi ulang Kentang Goreng 30 pcs'). Masukkan ID produk dan jumlah yang ditambahkan ke 'restock_items'.\n"
            . "- 'general_chat': Jika Owner menyapa atau bertanya hal di luar ketiga tugas di atas.\n\n"
            . "Kembalikan output dalam format JSON murni dengan struktur berikut:\n"
            . "{\n"
            . "  \"intent\": \"report_query\" | \"check_low_stock\" | \"restock_product\" | \"general_chat\",\n"
            . "  \"range\": \"today\" | \"7_days\" | \"custom\",\n"
            . "  \"start_date\": \"YYYY-MM-DD\" | null,\n"
            . "  \"end_date\": \"YYYY-MM-DD\" | null,\n"
            . "  \"cashier_id\": integer | null,\n"
            . "  \"export_format\": \"none\" | \"pdf\" | \"excel\",\n"
            . "  \"export_pdf\": boolean,\n"
            . "  \"restock_items\": [\n"
            . "    { \"product_id\": integer, \"qty_to_add\": integer }\n"
            . "  ],\n"
            . "  \"reply_summary\": \"Teks pengantar atau jawaban yang sopan, luwes, dan nyambung untuk Owner\"\n"
            . "}";

        $result  = $this->callGeminiApiWithFallback($systemPrompt, $message, $chatHistory);
        $decoded = $this->cleanAndDecodeJson($result['text']);

        if ($decoded && isset($decoded['intent'])) {
            // Sinkronisasi field export_pdf dan export_format
            if (empty($decoded['export_format']) || $decoded['export_format'] === 'none') {
                if (!empty($decoded['export_pdf'])) {
                    $decoded['export_format'] = 'pdf';
                }
            }
            $decoded['export_pdf'] = ($decoded['export_format'] ?? 'none') === 'pdf';

            return [
                'parsed_intent' => $decoded,
                'llm_error'     => $result['error'],
                'model_used'    => $result['model'],
            ];
        }

        return [
            'parsed_intent' => $this->localOwnerFallbackParser($message, $cashiers->toArray(), $products->toArray(), $chatHistory),
            'llm_error'     => $result['error'],
            'model_used'    => 'local_fallback_parser',
        ];
    }

    /**
     * Memproses pesan dari Pelanggan dengan Multi-Turn Memory agar nyambung & berkualitas
     */
    public function processCustomerOrder(Store $store, string $message, array $currentCart = [], array $chatHistory = []): array
    {
        $products = Product::where('store_id', $store->id)
            ->where('is_active', true)
            ->with(['stock', 'category'])
            ->get()
            ->map(function ($product) {
                return [
                    'id'       => $product->id,
                    'category' => $product->category?->name ?? 'Menu Utama',
                    'name'     => $product->name,
                    'price'    => (int) $product->price,
                    'stock'    => $product->stock ? (int) $product->stock->quantity : 0,
                ];
            })
            ->filter(fn($item) => $item['stock'] > 0)
            ->values();

        $storeInfo     = $this->getStoreOperationalContext($store);
        $formattedMenu = $this->formatMenuByCategory($products->toArray(), $store->name);

        $systemPrompt = "Anda adalah asisten kasir virtual WhatsApp yang ramah, responsif, dan cerdas untuk toko '{$store->name}'.\n\n"
            . "DATA FAKTA TOKO SAAT INI:\n"
            . "- Status Operasional: Toko saat ini {$storeInfo['status_text']}.\n"
            . "- Informasi Promosi: {$storeInfo['promo_summary']}\n"
            . "- Alamat Toko: {$storeInfo['address']}.\n"
            . "- Metode Pembayaran: HANYA bisa menggunakan metode QRIS Dinamis (Tidak menerima pembayaran Cash/Tunai/COD/Transfer manual).\n"
            . "- Daftar Produk & Harga: " . json_encode($products) . ".\n"
            . "- Isi Keranjang Pelanggan Saat Ini: " . json_encode(array_values($currentCart)) . ".\n\n"
            . "ATURAN AGAR PERCAKAPAN NYAMBUNG & BERKUALITAS (SANGAT PENTING):\n"
            . "1. Pahami Konteks Riwayat Obrolan: Jika pada pesan sebelumnya pelanggan menanyakan harga/ketersediaan suatu produk (misal: 'Kopi Susu berapa?') lalu di pesan ini pelanggan membalas 'Mau 2 ya' atau 'Pesan 1', Anda WAJIB mengenali produk yang dimaksud dari riwayat chat dan menetapkan intent sebagai 'add_to_cart'.\n"
            . "2. Teknik 'Acknowledge & Bridge' untuk pertanyaan di luar pemesanan langsung:\n"
            . "   - Jika pelanggan bertanya 'Apakah bisa bayar cash/tunai?': Tetapkan intent 'ask_cash_payment' dan jawab dengan sopan, misalnya: 'Mohon maaf Kak, untuk pembayaran pemesanan via WhatsApp hanya bisa menggunakan metode QRIS saja (belum menerima cash/tunai).'\n"
            . "   - Jika pelanggan bertanya 'Apakah ada promo?': Tetapkan intent 'out_of_topic', jelaskan detail promo dari DATA FAKTA TOKO (sebutkan apakah untuk semua produk atau produk tertentu), lalu tanyakan dengan ramah apakah Kakak tertarik memesan.\n"
            . "   - Jika pelanggan bertanya hal di luar topik (lokasi, jam buka, atau obrolan santai lainnya): Tetapkan intent 'out_of_topic', jawab pertanyaannya secara langsung, ramah, dan luwes (1-2 kalimat) lalu kaitkan kembali secara halus ke layanan pemesanan di {$store->name}.\n"
            . "3. Jangan pernah mengarang nama produk, harga, atau promo yang tidak ada di DATA FAKTA TOKO.\n\n"
            . "ATURAN INTENT:\n"
            . "1. 'greeting' : Hanya jika pelanggan menyapa awal (halo, hai, p, assalamualaikum, pagi/siang/malam) tanpa bertanya hal lain.\n"
            . "2. 'ask_menu' : Jika pelanggan meminta daftar menu lengkap atau katalog produk.\n"
            . "3. 'add_to_cart' : Jika pelanggan memesan produk yang tersedia (baik menyebut nama produk langsung maupun merujuk produk yang baru dibahas di riwayat chat). Isi array 'items' ({product_id, qty}).\n"
            . "4. 'product_not_found' : Jika pelanggan mencari/memesan produk yang tidak ada di daftar produk toko. Jawab sopan bahwa produk tersebut belum tersedia.\n"
            . "5. 'ask_cash_payment' : Jika pelanggan menanyakan pembayaran tunai/cash/COD/bayar di kasir.\n"
            . "6. 'confirm_checkout' : Jika pelanggan sudah selesai memilih dan ingin lanjut bayar ('cukup', 'lanjut bayar', 'udah itu aja', 'selesai', 'bayar', 'checkout').\n"
            . "7. 'cancel_order' : Jika pelanggan ingin membatalkan pesanan.\n"
            . "8. 'out_of_topic' : Untuk pertanyaan seputar promo, tanya harga 1 item spesifik tanpa langsung memesan, tanya jam buka, lokasi, atau topik lain di luar pemesanan langsung.\n\n"
            . "Kembalikan output dalam format JSON murni:\n"
            . "{\n"
            . "  \"intent\": \"greeting\" | \"ask_menu\" | \"add_to_cart\" | \"product_not_found\" | \"ask_cash_payment\" | \"confirm_checkout\" | \"cancel_order\" | \"out_of_topic\",\n"
            . "  \"items\": [\n"
            . "    { \"product_id\": integer, \"qty\": integer }\n"
            . "  ],\n"
            . "  \"message\": \"Balasan yang ramah, natural, nyambung dengan konteks percakapan, dan langsung menjawab pertanyaan pelanggan (1-3 kalimat)\"\n"
            . "}";

        $result  = $this->callGeminiApiWithFallback($systemPrompt, $message, $chatHistory);
        $decoded = $this->cleanAndDecodeJson($result['text']);

        if ($decoded && isset($decoded['intent'])) {
            if ($decoded['intent'] === 'order_food') {
                $decoded['intent'] = 'add_to_cart';
            }
            $decoded['llm_error']      = $result['error'];
            $decoded['model_used']     = $result['model'];
            $decoded['formatted_menu'] = $formattedMenu;
            return $decoded;
        }

        // Fallback lokal jika Gemini gangguan/limit
        $fallbackOrder = $this->localFallbackParser(
            $products->toArray(),
            $message,
            $store->name,
            $currentCart,
            $formattedMenu,
            $storeInfo,
            $chatHistory
        );
        $fallbackOrder['llm_error']      = $result['error'];
        $fallbackOrder['model_used']     = 'local_fallback_parser';
        $fallbackOrder['formatted_menu'] = $formattedMenu;

        return $fallbackOrder;
    }

    /**
     * Format daftar menu dikelompokkan berdasarkan Kategori
     */
    public function formatMenuByCategory(array $products, string $storeName): string
    {
        if (empty($products)) {
            return "Mohon maaf Kak, saat ini seluruh stok produk di *{$storeName}* sedang habis.";
        }

        $grouped = collect($products)->groupBy('category');
        $text = "📋 *DAFTAR MENU " . strtoupper($storeName) . "*\n";

        foreach ($grouped as $categoryName => $items) {
            $text .= "\n📂 *{$categoryName}*\n";
            foreach ($items as $item) {
                $priceFormatted = number_format($item['price'], 0, ',', '.');
                $text .= "• {$item['name']} — *Rp {$priceFormatted}*\n";
            }
        }

        $sampleProduct = $products[0]['name'] ?? 'Produk';
        $text .= "\n💡 _Untuk memesan, silakan ketik jumlah dan nama produk (Contoh: *2 {$sampleProduct}*), atau tanyakan jika ingin cek promo yang berlaku ya Kak!_";
        return $text;
    }

    /**
     * Memanggil Gemini API dengan Multi-Turn Chat History, mekanisme retry, dan fallback model
     */
    private function callGeminiApiWithFallback(string $systemInstruction, string $userMessage, array $chatHistory = []): array
    {
        $lastError = null;

        // Susun riwayat percakapan (Multi-turn contents) agar Gemini memahami konteks sebelumnya
        $contents = [];
        foreach ($chatHistory as $turn) {
            $turnText = trim((string) ($turn['text'] ?? ''));
            if ($turnText !== '') {
                $role = ($turn['role'] ?? 'user') === 'model' ? 'model' : 'user';
                $contents[] = [
                    'role'  => $role,
                    'parts' => [['text' => $turnText]],
                ];
            }
        }

        // Tambahkan pesan terbaru pengguna di urutan paling akhir
        $contents[] = [
            'role'  => 'user',
            'parts' => [['text' => $userMessage]],
        ];

        foreach ($this->fallbackModels as $model) {
            for ($attempt = 1; $attempt <= 2; $attempt++) {
                try {
                    $url = "https://generativelanguage.googleapis.com/v1beta/models/{$model}:generateContent?key=" . $this->apiKey;

                    $response = Http::withoutVerifying()
                        ->timeout(15)
                        ->withHeaders(['Content-Type' => 'application/json'])
                        ->post($url, [
                            'system_instruction' => [
                                'parts' => [['text' => $systemInstruction]]
                            ],
                            'contents' => $contents,
                            'generationConfig' => [
                                'responseMimeType' => 'application/json',
                                'temperature'      => 0.25,
                            ]
                        ]);

                    if ($response->successful()) {
                        $data = $response->json();
                        $text = $data['candidates'][0]['content']['parts'][0]['text'] ?? '{}';
                        return ['text' => $text, 'error' => null, 'model' => $model];
                    }

                    $lastError = $response->json()['error']['message'] ?? $response->body();
                    Log::warning("Gemini Model {$model} (Attempt {$attempt}) gagal: {$lastError}");

                    if ($response->status() === 503) {
                        sleep(1);
                        continue;
                    }

                    break;
                } catch (\Exception $e) {
                    $lastError = $e->getMessage();
                    Log::error("Gemini Exception ({$model}): " . $lastError);
                    break;
                }
            }
        }

        return ['text' => '{}', 'error' => $lastError, 'model' => 'none'];
    }

    /**
     * Membersihkan markdown block (```json ... ```) jika Gemini menyertakannya sebelum json_decode
     */
    private function cleanAndDecodeJson(string $rawText): ?array
    {
        $cleaned = trim($rawText);
        $cleaned = preg_replace('/^```(?:json)?\s*/i', '', $cleaned);$cleaned = preg_replace('/\s*```$/', '', $cleaned);

        $decoded = json_decode(trim($cleaned), true);
        return is_array($decoded) ? $decoded : null;
    }

    /**
     * Parser cadangan Pelanggan (tetap kontekstual terhadap riwayat chat & keranjang jika API Gemini limit/gangguan)
     */
    private function localFallbackParser(
        array $products,
        string $message,
        string $storeName,
        array $currentCart,
        string $formattedMenu,
        array $storeInfo,
        array $chatHistory = []
    ): array {
        $lowerMsg = strtolower(trim($message));

        // 1. Tanya Pembayaran Cash / Tunai
        if (preg_match('/\b(cash|tunai|cod|bayar di tempat|uang pas|bayar langsung)\b/i', $lowerMsg)) {
            return [
                'intent'  => 'ask_cash_payment',
                'items'   => [],
                'message' => "Mohon maaf Kak, untuk pembayaran hanya bisa menggunakan metode *QRIS Dinamis* saja (belum bisa menggunakan cash/tunai).",
            ];
        }

        // 2. Tanya Promo / Diskon (Mengecek apakah ada pertanyaan promo produk tertentu)
        if (preg_match('/\b(promo|promosi|diskon|potongan|voucher)\b/i', $lowerMsg)) {
            $reply = $storeInfo['promo_summary'] . " Apakah ada menu yang ingin Kakak pesan hari ini?";
            return [
                'intent'  => 'out_of_topic',
                'items'   => [],
                'message' => $reply,
            ];
        }

        // 3. Tanya Toko Buka / Tutup
        if (preg_match('/\b(buka|tutup|jam berapa|operasional|udah buka|sudah buka|masih buka)\b/i', $lowerMsg)) {
            $reply = $storeInfo['is_open']
                ? "Halo Kak, saat ini toko *{$storeName}* sudah buka dan siap melayani pesanan Kakak. Ada menu yang ingin dipesan?"
                : "Mohon maaf Kak, saat ini toko *{$storeName}* masih tutup. Silakan hubungi kami kembali pada jam operasional ya.";

            return [
                'intent'  => 'out_of_topic',
                'items'   => [],
                'message' => $reply,
            ];
        }

        // 4. Tanya Lokasi / Alamat
        if (preg_match('/\b(lokasi|alamat|dimana|di mana|cabang|tempatnya|maps)\b/i', $lowerMsg)) {
            return [
                'intent'  => 'out_of_topic',
                'items'   => [],
                'message' => "Lokasi toko *{$storeName}* berada di: *{$storeInfo['address']}*. Kakak juga bisa langsung memesan dari sini dan mengambilnya saat sudah siap ya!",
            ];
        }

        // 5. Batal Pesanan
        if (preg_match('/\b(batal|cancel|gak jadi|nggak jadi|hapus pesanan)\b/i', $lowerMsg)) {
            return [
                'intent'  => 'cancel_order',
                'items'   => [],
                'message' => "Baik Kak, pesanan di keranjang Anda telah dibatalkan.",
            ];
        }

        // 6. Konfirmasi selesai memilih / Checkout
        if (!empty($currentCart) && preg_match('/^(tidak|tidak ada|gak|nggak|cukup|udah|sudah|selesai|lanjut|lanjut bayar|bayar|ok|oke|itu aja|itu saja|checkout|buat qris)$/i', $lowerMsg)) {
            return [
                'intent'  => 'confirm_checkout',
                'items'   => [],
                'message' => 'Baik Kak, tagihan QRIS untuk pesanan Anda segera kami proses.',
            ];
        }

        // 7. Cek apakah pelanggan hanya menanyakan harga sebuah produk tanpa kata pesan/beli
        $isAskingPriceOnly = preg_match('/\b(berapa|harganya|harga)\b/i', $lowerMsg)
            && !preg_match('/\b(pesan|beli|order|mau|tambah)\b/i', $lowerMsg);

        if ($isAskingPriceOnly) {
            foreach ($products as $product) {
                if (str_contains($lowerMsg, strtolower($product['name']))) {
                    $priceFmt = number_format($product['price'], 0, ',', '.');
                    return [
                        'intent'  => 'out_of_topic',
                        'items'   => [],
                        'message' => "Untuk *{$product['name']}* harganya *Rp {$priceFmt}* per porsi/pcs Kak (Stok tersedia: {$product['stock']}). Mau pesan berapa Kak?",
                    ];
                }
            }
        }

        // 8. Cek kecocokan produk yang dipesan secara langsung di kalimat saat ini
        $matchedItems = [];
        foreach ($products as $product) {
            $productNameLower = strtolower($product['name']);
            if (str_contains($lowerMsg, $productNameLower)) {
                $qty = 1;
                $escapedName = preg_quote($productNameLower, '/');

                if (preg_match('/(\d+)\s*(?:porsi|bungkus|pcs|cup|gelas|x)?\s*' . $escapedName . '/i', $lowerMsg, $m)) {
                    $qty = (int) $m[1];
                } elseif (preg_match('/' . $escapedName . '\s*(?:x|sebanyak|sejumlah|pesan|beli)?\s*(\d+)/i', $lowerMsg, $m)) {
                    $val = (int) $m[1];
                    $qty = ($val >= 1000 && $product['price'] > 0)
                        ? max(1, (int) floor($val / $product['price']))
                        : $val;
                }

                $matchedItems[] = [
                    'product_id' => $product['id'],
                    'qty'        => max(1, $qty),
                ];
            }
        }

        // 9. Konteks Multi-turn Fallback: Jika pelanggan hanya mengetik "Mau 2 ya" atau "Pesan 3" tanpa menyebut nama produk,
        // cari nama produk terakhir yang baru saja dibahas di $chatHistory
        if (empty($matchedItems) && preg_match('/^(?:mau|pesan|beli|ambil|jadi|tambah)?\s*(\d+)\s*(?:porsi|bungkus|pcs|cup|ya|aja|saja)?$/i', $lowerMsg, $mQty)) {
            $qtyFromContext = (int) $mQty[1];
            if ($qtyFromContext > 0 && $qtyFromContext < 100 && !empty($chatHistory)) {
                $recentHistory = array_reverse($chatHistory);
                foreach ($recentHistory as $turn) {
                    $histText = strtolower($turn['text'] ?? '');
                    foreach ($products as $product) {
                        if (str_contains($histText, strtolower($product['name']))) {
                            $matchedItems[] = [
                                'product_id' => $product['id'],
                                'qty'        => $qtyFromContext,
                            ];
                            break 2;
                        }
                    }
                }
            }
        }

        if (!empty($matchedItems)) {
            return [
                'intent'  => 'add_to_cart',
                'items'   => $matchedItems,
                'message' => 'Produk berhasil dimasukkan ke daftar pesanan Anda.',
            ];
        }

        // 10. Sapaan awal (halo, hai, p)
        if (preg_match('/^(halo|hai|hi|p|pagi|siang|sore|malam|assalamualaikum|permisi|min|kak|admin)$/i', $lowerMsg)) {
            return [
                'intent'  => 'greeting',
                'items'   => [],
                'message' => "Halo Kak! Selamat datang di *{$storeName}*. Ada yang bisa saya bantu untuk pesanan Kakak hari ini?\n\n" . $formattedMenu,
            ];
        }

        // 11. Tanya Menu / Daftar Harga
        if (preg_match('/\b(menu|daftar|harga|produk|jual apa|makanan|minuman|katalog)\b/i', $lowerMsg)) {
            return [
                'intent'  => 'ask_menu',
                'items'   => [],
                'message' => "Berikut daftar menu dan harga di *{$storeName}* Kak:\n\n" . $formattedMenu,
            ];
        }

        // 12. Produk tidak ditemukan
        if (preg_match('/\b(pesan|beli|order|mau|cari|ada)\b/i', $lowerMsg)) {
            return [
                'intent'  => 'product_not_found',
                'items'   => [],
                'message' => "Mohon maaf Kak, untuk saat ini produk tersebut belum tersedia di *{$storeName}*. Silakan pilih dari menu yang tersedia ya Kak.",
            ];
        }

        // 13. Di luar topik lainnya -> Jawab sopan dan arahkan kembali secara halus
        return [
            'intent'  => 'out_of_topic',
            'items'   => [],
            'message' => "Terima kasih telah menghubungi *{$storeName}* Kak! 🙏 Untuk informasi menu, promo yang sedang berlaku, atau pemesanan via QRIS, silakan beri tahu saya ya Kak.",
        ];
    }

    /**
     * Parser cadangan untuk perintah Owner (Laporan, PDF/Excel, Cek Stok Menipis, & Tambah Stok Global)
     */
    private function localOwnerFallbackParser(string $message, array $cashiers, array $products = [], array $chatHistory = []): array
    {
        $lower = strtolower(trim($message));

        // 1. Cek apakah Owner ingin menambah stok produk global
        if (preg_match('/\b(tambah|restock|isi ulang|update)\s+stok\b/i', $lower)) {
            $restockItems = [];
            foreach ($products as $prod) {
                $pName = strtolower($prod['name']);
                if (str_contains($lower, $pName)) {
                    $escaped = preg_quote($pName, '/');
                    $qty = 0;
                    if (preg_match('/' . $escaped . '\s*(?:sebanyak|sejumlah|\+)?\s*(\d+)/i', $lower, $m)) {
                        $qty = (int) $m[1];
                    } elseif (preg_match('/(\d+)\s*(?:pcs|porsi|bungkus|item|stok)?\s*(?:untuk|ke)?\s*' . $escaped . '/i', $lower, $m)) {
                        $qty = (int) $m[1];
                    }
                    if ($qty > 0) {
                        $restockItems[] = [
                            'product_id' => $prod['id'],
                            'qty_to_add' => $qty,
                        ];
                    }
                }
            }

            return [
                'intent'        => 'restock_product',
                'range'         => 'today',
                'start_date'    => null,
                'end_date'      => null,
                'cashier_id'    => null,
                'export_format' => 'none',
                'export_pdf'    => false,
                'restock_items' => $restockItems,
                'reply_summary' => 'Memproses penambahan stok produk global.',
            ];
        }

        // 2. Cek apakah Owner menanyakan stok yang menipis
        if (preg_match('/\b(stok\s+menipis|stok\s+habis|cek\s+stok|sisa\s+stok|info\s+stok)\b/i', $lower)) {
            return [
                'intent'        => 'check_low_stock',
                'range'         => 'today',
                'start_date'    => null,
                'end_date'      => null,
                'cashier_id'    => null,
                'export_format' => 'none',
                'export_pdf'    => false,
                'restock_items' => [],
                'reply_summary' => 'Berikut informasi stok produk global yang sedang menipis.',
            ];
        }

        // 3. Cek apakah Owner meminta laporan atau export PDF/Excel
        $isReportOrExport = preg_match('/\b(laporan|omzet|penjualan|transaksi|rekap|pendapatan|hari ini|7 hari|seminggu|minggu|tanggal|kasir|pdf|excel|xls|csv|download|unduh|cetak)\b/i', $lower);

        if (!$isReportOrExport) {
            return [
                'intent'        => 'general_chat',
                'range'         => 'today',
                'start_date'    => null,
                'end_date'      => null,
                'cashier_id'    => null,
                'export_format' => 'none',
                'export_pdf'    => false,
                'restock_items' => [],
                'reply_summary' => "Halo Owner! Ada yang bisa saya bantu? Anda dapat meminta *Laporan Penjualan* (Harian, 7 Hari, Custom Tanggal, Filter Kasir), mengunduhnya ke *PDF/Excel*, atau *Menambah Stok Produk Global*.",
            ];
        }

        $range     = 'today';
        $startDate = null;
        $endDate   = null;

        if (preg_match('/(\d{4}-\d{2}-\d{2})\s*(?:sampai|s\/d|sd|hingga|-|ke)\s*(\d{4}-\d{2}-\d{2})/i', $lower, $m)) {
            $range     = 'custom';
            $startDate = $m[1];
            $endDate   = $m[2];
        } elseif (str_contains($lower, '7 hari') || str_contains($lower, 'seminggu') || str_contains($lower, 'minggu')) {
            $range = '7_days';
        }

        $cashierId = null;
        foreach ($cashiers as $c) {
            if (str_contains($lower, strtolower($c['name']))) {
                $cashierId = $c['id'];
                break;
            }
        }

        $exportFormat = 'none';
        if (preg_match('/\b(excel|xls|xlsx|csv|spreadsheet)\b/i', $lower)) {
            $exportFormat = 'excel';
        } elseif (preg_match('/\b(pdf|cetak|print)\b/i', $lower)) {
            $exportFormat = 'pdf';
        }

        return [
            'intent'        => 'report_query',
            'range'         => $range,
            'start_date'    => $startDate,
            'end_date'      => $endDate,
            'cashier_id'    => $cashierId,
            'export_format' => $exportFormat,
            'export_pdf'    => $exportFormat === 'pdf',
            'restock_items' => [],
            'reply_summary' => 'Berikut adalah ringkasan laporan penjualan toko Anda.',
        ];
    }

    private function readEnvValue(string $key, string $default = ''): string
    {
        if (file_exists(base_path('.env'))) {
            $envContent = file_get_contents(base_path('.env'));
            if (preg_match('/^' . preg_quote($key, '/') . '=(.*)$/m', $envContent, $matches)) {
                return trim($matches[1], " \t\n\r\0\x0B\"'");
            }
        }
        return trim((string) env($key, $default));
    }
}