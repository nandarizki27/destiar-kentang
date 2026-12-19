<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CashierSession;
use App\Models\Order;
use App\Models\Product;
use App\Models\Promotion;
use App\Models\Store;
use App\Models\User;
use App\Services\Payment\PaymentServiceInterface;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Str;

class BotCustomerController extends Controller
{
    protected PaymentServiceInterface $paymentService;

    public function __construct(PaymentServiceInterface $paymentService)
    {
        $this->paymentService = $paymentService;
    }

    /**
     * PINTU MASUK WEBHOOK FONNTE (ROUTER OTOMATIS KE N8N DOCKER)
     * Endpoint: POST /api/v1/whatsapp/webhook
     */
    public function handleWebhookRouter(Request $request)
    {
        Log::info('Incoming Fonnte Webhook to Router:', $request->all());

        // Jalankan pengecekan otomatis untuk order WA yang baru lunas / expired
        $this->processPendingOrdersLifecycle();

        $senderRaw = $request->input('sender') ?? $request->input('from');
        $message   = trim($request->input('message') ?? $request->input('body') ?? '');
        $deviceBot = $request->input('device') ?? $request->input('to');
        $mediaUrl  = $request->input('url') ?? null;

        if (empty($senderRaw)) {
            return response()->json(['status' => 'ignored', 'reason' => 'empty sender'], 200);
        }

        $senderPhone = $this->toLocalPhone($senderRaw);
        $botPhone    = $this->toLocalPhone($deviceBot ?? '');

        if (!empty($botPhone) && $senderPhone === $botPhone) {
            return response()->json(['status' => 'ignored', 'reason' => 'self message'], 200);
        }

        if (!empty($mediaUrl) && empty($message)) {
            $message = '[PELANGGAN_MENGIRIM_GAMBAR_BUKTI_TRANSFER]';
        }

        // Cek apakah pengirim adalah Owner (mendukung format 08... maupun 628...)
        $phoneVariants = $this->getPhoneVariants($senderPhone);
        $senderUser    = User::whereIn('phone', $phoneVariants)->where('is_active', true)->first();
        $isOwner       = $senderUser && $senderUser->hasRole('owner');

        $messageForN8n = $message;

        // 1. JIKA PENGIRIM ADALAH OWNER:
        if ($isOwner && !empty($senderPhone)) {
            Cache::put('wa_last_owner_phone', $senderPhone, now()->addMinutes(60));
            Cache::put('wa_last_owner_message', $message, now()->addMinutes(60));

            $lowerOwnerMsg = strtolower($message);

            // Jika Owner mengetik perintah tambah stok (format singkat maupun kalimat natural manusia),
            // pastikan tidak tertahan di state pemilihan periode/kasir laporan
            $isStockUpdateCommand = preg_match('/\b(stok|tambah|menambah|tambahkan|tambahin|update)\b/i', $lowerOwnerMsg)
                && preg_match('/\d+/', $lowerOwnerMsg)
                && !preg_match('/\b(hari|minggu|bulan|tahun)\b/i', $lowerOwnerMsg)
                && !preg_match('/\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}/', $lowerOwnerMsg);

            if ($isStockUpdateCommand) {
                Cache::forget('wa_owner_waiting_period');
                Cache::forget('wa_owner_waiting_cashier');
            }

            $isWaitingPeriod  = (bool) Cache::get('wa_owner_waiting_period', false);
            $isWaitingCashier = (bool) Cache::get('wa_owner_waiting_cashier', false);

            // a. Jika Owner mengirim sapaan / kembali ke menu utama -> reset sesi memori n8n
            if (preg_match('/^(halo|hai|hi|menu|p|pagi|siang|sore|malam|mulai)$/i', $lowerOwnerMsg)) {
                $this->incrementCustomerSessionVersion($senderPhone);
                Cache::forget('wa_owner_report_completed');
            }
            // b. Jika Owner sedang di level Menu Utama (TIDAK sedang memilih sub-menu periode atau kasir)
            elseif (!$isWaitingPeriod && !$isWaitingCashier && !$isStockUpdateCommand) {
                if ($lowerOwnerMsg === '1' || preg_match('/^(laporan|cek laporan)$/i', $lowerOwnerMsg)) {
                    // Reset sesi jika sebelumnya sudah pernah melihat/mengunduh laporan agar URL PDF/Excel lama hilang dari memori AI
                    if (Cache::pull('wa_owner_report_completed', false)) {
                        $this->incrementCustomerSessionVersion($senderPhone);
                    }
                    $messageForN8n = 'Saya memilih Menu 1: Laporan Penjualan & Pengeluaran';
                } elseif ($lowerOwnerMsg === '2' || preg_match('/^(cek stok|cek produk|produk|stok)$/i', $lowerOwnerMsg)) {
                    $messageForN8n = 'Saya memilih Menu 2: Cek Produk & Stok';
                } elseif ($lowerOwnerMsg === '3' || preg_match('/^(daftar kasir|cek kasir|kasir)$/i', $lowerOwnerMsg)) {
                    $messageForN8n = 'Saya memilih Menu 3: Daftar Kasir';
                } elseif (
                    Cache::get('wa_owner_report_completed', false) &&
                    !preg_match('/(pdf|excel|xlsx|csv|unduh|download|cetak|stok|tambah|menambah|update)/i', $lowerOwnerMsg)
                ) {
                    // Jika Owner langsung mengetik periode baru setelah selesai laporan sebelumnya
                    $this->incrementCustomerSessionVersion($senderPhone);
                    Cache::forget('wa_owner_report_completed');
                }
            }

            try {
                app(\App\Http\Controllers\Api\V1\BotOwnerController::class)->captureOwnerIntentFromWebhook($message);
            } catch (\Throwable $e) {
                Log::warning('captureOwnerIntentFromWebhook warning: ' . $e->getMessage());
            }
        }

        // 2. JIKA PENGIRIM ADALAH PELANGGAN (CUSTOMER):
        if (!$isOwner && !empty($senderPhone)) {
            Cache::put('wa_last_customer_phone', $senderPhone, now()->addMinutes(30));

            $lowerMsg = strtolower($message);

            if (preg_match('/^(halo|hai|hi|p|pesan|order|mau pesan|beli|mulai|batal|cancel)$/i', $lowerMsg)) {
                if ($lowerMsg === 'batal' || $lowerMsg === 'cancel') {
                    $this->clearCustomerCartCache($senderPhone);
                    $this->incrementCustomerSessionVersion($senderPhone);
                } elseif (Cache::has("wa_has_generated_qris_{$senderPhone}")) {
                    $this->clearCustomerCartCache($senderPhone);
                    $this->incrementCustomerSessionVersion($senderPhone);
                    Cache::forget("wa_has_generated_qris_{$senderPhone}");
                }
            } else {
                $this->captureCartItemsFromCustomerMessage($senderPhone, $message);
            }
        }

        $sessionVersion = (int) Cache::get("wa_session_ver_{$senderPhone}", 1);
        $sessionKey     = "{$senderPhone}_v{$sessionVersion}";

        $n8nBaseUrl = env('N8N_WEBHOOK_BASE_URL', 'http://localhost:5678/webhook');
        $targetWebhook = $isOwner
            ? "{$n8nBaseUrl}/pos-owner"
            : "{$n8nBaseUrl}/pos-customer";

        try {
            $response = Http::timeout(45)->post($targetWebhook, [
                'sender'      => $senderPhone,
                'session_key' => $sessionKey,
                'device'      => $botPhone,
                'message'     => $messageForN8n,
                'raw_message' => $message,
                'url'         => $mediaUrl,
                'is_owner'    => $isOwner,
                'store_id'    => $senderUser?->store_id,
            ]);

            return response()->json([
                'status'      => 'forwarded_to_n8n',
                'role'        => $isOwner ? 'owner' : 'customer',
                'session_key' => $sessionKey,
                'n8n_target'  => $targetWebhook,
                'n8n_status'  => $response->status(),
            ], 200);
        } catch (\Exception $e) {
            Log::error('Gagal meneruskan ke n8n: ' . $e->getMessage());
            return response()->json([
                'status'  => 'error',
                'message' => 'Gagal menghubungi container n8n: ' . $e->getMessage(),
            ], 500);
        }
    }

    /**
     * Tool `check_branch_status`
     * Endpoint: GET /api/v1/bot/customer/check-branch-status
     */
    public function checkBranchStatus()
    {
        $this->processPendingOrdersLifecycle();
        $openBranches = $this->getOpenBranchesList();

        return response()->json([
            'all_closed'    => empty($openBranches),
            'open_count'    => count($openBranches),
            'open_branches' => $openBranches,
            'instruction'   => empty($openBranches)
                ? 'SEMUA cabang sedang tutup (tidak ada sesi kasir yang open). Tolak pesanan dengan sopan dan hentikan percakapan.'
                : 'Toko sedang BUKA. Jika pelanggan baru menyapa di Tahap 1, jangan suruh pilih cabang dulu (langsung tawarkan 1. Promo Hari Ini atau 2. Lihat Semua Menu). Jika pelanggan sudah selesai memilih menu (bilang Cukup di Tahap 3) atau ingin Ubah Cabang, tampilkan daftar cabang yang buka di atas menggunakan opsi angka (1, 2, dst). Saat memanggil calculate_cart, wajib kirimkan option_number cabang yang dipilih pelanggan (misal 1 atau 2) ke parameter store_id.',
        ], 200);
    }

    /**
     * Tool `get_menu_and_promo`
     * Endpoint: GET /api/v1/bot/customer/menu-and-promo
     * Menampilkan produk dikelompokkan rapi per Kategori (tanpa pengulangan kategori) & Promo yang aktif hari ini.
     */
    public function getMenuAndPromo(Request $request)
    {
        $today = Carbon::now('Asia/Jakarta')->toDateString();

        $products = Product::where('is_active', true)
            ->with(['stock', 'category'])
            ->get()
            ->map(function ($product) {
                $catName  = $product->category?->name ?? 'Menu Utama';
                $priceFmt = 'Rp ' . number_format((int) $product->price, 0, ',', '.');
                return [
                    'product_id' => $product->id,
                    'sku'        => $product->sku ?? '-',
                    'category'   => $catName,
                    'name'       => $product->name,
                    'price'      => (int) $product->price,
                    'price_fmt'  => $priceFmt,
                    'stock'      => $product->stock ? (int) $product->stock->quantity : 0,
                ];
            })
            ->filter(fn($item) => $item['stock'] > 0)
            ->values();

        // Kelompokkan berdasarkan kategori dan susun teks WhatsApp yang rapi (tanpa pengulangan kategori)
        $grouped = $products->groupBy('category');
        $menusByCategory = [];
        $menuTextLines   = ["📋 *DAFTAR MENU KAMI*\n"];

        foreach ($grouped as $categoryName => $items) {
            $menuTextLines[] = "🏷️ *{$categoryName}*";
            $catItems = [];
            foreach ($items as $item) {
                $menuTextLines[] = "• {$item['name']} — {$item['price_fmt']}";
                $catItems[] = [
                    'product_id' => $item['product_id'],
                    'name'       => $item['name'],
                    'price'      => $item['price'],
                    'price_fmt'  => $item['price_fmt'],
                ];
            }
            $menuTextLines[] = ""; // baris kosong antar kategori
            $menusByCategory[] = [
                'category_name' => $categoryName,
                'items'         => $catItems,
            ];
        }

        $formattedMenuText = trim(implode("\n", $menuTextLines));

        // Filter promo: HANYA yang is_active = true DAN start_date <= today <= end_date
        $promos = Promotion::with('products')
            ->where('is_active', true)
            ->whereNotNull('start_date')
            ->whereNotNull('end_date')
            ->whereDate('start_date', '<=', $today)
            ->whereDate('end_date', '>=', $today)
            ->get()
            ->filter(fn(Promotion $p) => $p->isCurrentlyActive())
            ->map(function (Promotion $p) {
                $isPercentage = in_array(strtolower((string) $p->type), ['percentage', 'percent', 'persen']);
                $val = $isPercentage
                    ? ((int) $p->value) . '%'
                    : 'Rp ' . number_format((int) $p->value, 0, ',', '.');

                if ($isPercentage && !empty($p->max_discount) && (int) $p->max_discount > 0) {
                    $val .= ' (Maks. diskon Rp ' . number_format((int) $p->max_discount, 0, ',', '.') . ')';
                }

                $min = !empty($p->min_purchase) && (int) $p->min_purchase > 0
                    ? 'Min. belanja Rp ' . number_format((int) $p->min_purchase, 0, ',', '.')
                    : 'Tanpa minimum belanja';

                $isProductScope = in_array(strtolower((string) $p->scope), ['product', 'products', 'specific_product', 'produk_tertentu']);
                $scopeDesc      = 'Berlaku untuk Seluruh Transaksi (Semua Menu)';
                $eligibleMenus  = [];

                if ($isProductScope) {
                    $eligibleMenus = $p->products->pluck('name')->toArray();
                    if (!empty($eligibleMenus)) {
                        $scopeDesc = 'Khusus produk: ' . implode(', ', $eligibleMenus);
                    } else {
                        $scopeDesc = 'Khusus produk tertentu';
                    }
                }

                $validPeriod = Carbon::parse($p->start_date)->format('d M Y') . ' - ' . Carbon::parse($p->end_date)->format('d M Y');

                return [
                    'promotion_id'   => $p->id,
                    'promo_name'     => $p->name,
                    'scope'          => $isProductScope ? 'product' : 'all',
                    'scope_detail'   => $scopeDesc,
                    'eligible_menus' => $eligibleMenus,
                    'discount_type'  => $isPercentage ? 'percentage' : 'nominal',
                    'discount'       => $val,
                    'min_purchase'   => $min,
                    'valid_period'   => $validPeriod,
                    'display_text'   => "• *{$p->name}*: Diskon {$val} ({$scopeDesc}, {$min}). Berlaku: {$validPeriod}",
                ];
            })
            ->values();

        $formattedPromoText = $promos->isNotEmpty()
            ? "📢 *PROMO HARI INI*\n" . $promos->pluck('display_text')->implode("\n")
            : "Saat ini sedang tidak ada promo aktif.";

        return response()->json([
            'status'               => 'success',
            'today_date'           => Carbon::now('Asia/Jakarta')->format('d M Y'),
            'has_promo'            => $promos->isNotEmpty(),
            'formatted_menu_text'  => $formattedMenuText,
            'formatted_promo_text' => $formattedPromoText,
            'promotions'           => $promos,
            'menus_by_category'    => $menusByCategory,
            'ai_instruction'       => 'Gunakan format pada formatted_menu_text saat menampilkan menu agar rapi (kategori dijadikan subjudul 🏷️ *Nama Kategori*, lalu di bawahnya • Nama Produk — Harga). JANGAN gunakan tanda ### atau #### dan JANGAN mengulang kata (Kategori: ...) di samping nama produk.',
            'order_guide'          => 'Format memesan: Pesan [Nama Menu] [Jumlah]',
        ], 200);
    }

    /**
     * TAHAP 4: Tool `calculate_cart`
     * Endpoint: POST/GET /api/v1/bot/customer/calculate-cart
     */
    public function calculateCart(Request $request)
    {
        $customerPhone = $this->resolveCustomerPhone($request);
        $rawBranchIn   = trim((string) ($request->input('store_id') ?? $request->query('store_id') ?? ''));

        // Prioritaskan pilihan cabang yang baru saja diketik langsung oleh pelanggan di WhatsApp (misal "2" atau "cabang 2")
        $selectedFromChat = Cache::get("wa_selected_branch_{$customerPhone}");
        if (!empty($selectedFromChat)) {
            $branchChoice = $selectedFromChat;
        } elseif ($rawBranchIn !== '' && strtoupper($rawBranchIn) !== 'AUTO') {
            $branchChoice = $rawBranchIn;
            Cache::put("wa_selected_branch_{$customerPhone}", $rawBranchIn, now()->addMinutes(30));
        } else {
            $branchChoice = '1';
        }

        $branchInfo = $this->resolveBranchInfo($branchChoice);
        Cache::put("wa_resolved_branch_{$customerPhone}", $branchInfo, now()->addMinutes(30));

        $itemsRaw   = $request->input('items_json') ?? $request->input('items') ?? $request->query('items_json') ?? $request->query('items') ?? '';
        $parsedList = $this->parseItemsInput($itemsRaw);

        $lastCalcTimeKey = "wa_calc_time_{$customerPhone}";
        $cachedRawItems  = Cache::get("wa_raw_cart_items_{$customerPhone}", []);
        $autoCartItems   = array_values(Cache::get("wa_auto_cart_{$customerPhone}", []));
        $lastCalcTime    = Cache::get($lastCalcTimeKey);

        if (empty($parsedList)) {
            $parsedList = !empty($cachedRawItems)
                ? $this->mergeRawItemLists($autoCartItems, $cachedRawItems)
                : $autoCartItems;
        } else {
            if (!empty($autoCartItems)) {
                $parsedList = $this->mergeRawItemLists($autoCartItems, $parsedList);
            }
            if ($lastCalcTime && abs(now()->diffInSeconds(Carbon::parse($lastCalcTime))) <= 4 && !empty($cachedRawItems)) {
                $parsedList = $this->mergeRawItemLists($cachedRawItems, $parsedList);
            }
        }

        Cache::put("wa_raw_cart_items_{$customerPhone}", $parsedList, now()->addMinutes(30));
        Cache::put($lastCalcTimeKey, now()->toDateTimeString(), now()->addMinutes(30));

        $cartResult = $this->buildValidatedCartData($branchInfo, $parsedList);

        if (!empty($cartResult['valid_items'])) {
            Cache::put("wa_validated_cart_{$customerPhone}", $cartResult, now()->addMinutes(30));
        }

        return response()->json($cartResult, 200);
    }

    /**
     * TAHAP 5: Tool `generate_qris`
     * Endpoint: POST/GET /api/v1/bot/customer/generate-qris
     */
    public function generateQris(Request $request)
    {
        $customerPhone = $this->resolveCustomerPhone($request);
        $rawBranchIn   = trim((string) ($request->input('store_id') ?? $request->query('store_id') ?? ''));

        // Gunakan cabang yang sudah dipilih pelanggan pada Tahap 4 (atau dari wa_selected_branch)
        $savedBranch      = Cache::get("wa_resolved_branch_{$customerPhone}");
        $selectedFromChat = Cache::get("wa_selected_branch_{$customerPhone}");

        if (!empty($savedBranch)) {
            $branchInfo = $savedBranch;
        } elseif (!empty($selectedFromChat)) {
            $branchInfo = $this->resolveBranchInfo($selectedFromChat);
        } else {
            $branchInfo = $this->resolveBranchInfo($rawBranchIn ?: '1');
        }

        $itemsRaw = $request->input('items_json') ?? $request->input('items') ?? $request->query('items_json') ?? $request->query('items') ?? '';

        if (empty($branchInfo['session_id'])) {
            return response()->json([
                'status'  => 'error',
                'message' => "Mohon maaf, saat ini sesi kasir di cabang {$branchInfo['branch_name']} sedang tutup.",
            ], 200);
        }

        $lock = Cache::lock("wa_lock_gen_qris_{$customerPhone}", 10);
        $lock->block(8);

        try {
            $parsedFromRequest = $this->parseItemsInput($itemsRaw);
            $cachedCart        = Cache::get("wa_validated_cart_{$customerPhone}");
            $cachedRawItems    = Cache::get("wa_raw_cart_items_{$customerPhone}", []);
            $autoCartItems     = array_values(Cache::get("wa_auto_cart_{$customerPhone}", []));

            $combinedRawItems = $parsedFromRequest;
            if (!empty($cachedRawItems)) {
                $combinedRawItems = $this->mergeRawItemLists($cachedRawItems, $combinedRawItems);
            }
            if (!empty($autoCartItems)) {
                $combinedRawItems = $this->mergeRawItemLists($autoCartItems, $combinedRawItems);
            }

            $cartCheck  = $this->buildValidatedCartData($branchInfo, $combinedRawItems);
            $validItems = $cartCheck['valid_items'] ?? [];

            if (empty($validItems) && !empty($cachedCart['valid_items'])) {
                $cartCheck  = $cachedCart;
                $validItems = $cachedCart['valid_items'];
            }

            if (empty($validItems)) {
                return response()->json([
                    'status'        => 'error',
                    'message'       => 'Tidak ada item valid yang dapat diproses karena stok habis atau daftar pesanan masih kosong.',
                    'removed_items' => $cartCheck['removed_items'] ?? [],
                ], 200);
            }

            // PROTEKSI ANTI PARALLEL-CALL
            $recentOrder = Order::where('customer_phone', $customerPhone)
                ->where('order_source', 'whatsapp')
                ->where('status', 'pending')
                ->where('created_at', '>=', now()->subSeconds(8))
                ->latest('id')
                ->first();

            if ($recentOrder) {
                DB::transaction(function () use ($recentOrder, $validItems, $cartCheck, $branchInfo) {
                    $recentOrder->items()->delete();
                    foreach ($validItems as $item) {
                        $recentOrder->items()->create([
                            'product_id'   => $item['product_id'],
                            'product_name' => $item['product_name'],
                            'price'        => $item['price'],
                            'quantity'     => $item['quantity'],
                            'subtotal'     => $item['subtotal'],
                        ]);
                    }
                    $recentOrder->update([
                        'store_id'           => $branchInfo['store_id'],
                        'cashier_session_id' => $branchInfo['session_id'],
                        'cashier_id'         => $branchInfo['cashier_id'],
                        'promotion_id'       => $cartCheck['promotion_id'] ?? null,
                        'subtotal'           => $cartCheck['subtotal'],
                        'discount'           => $cartCheck['discount'],
                        'total'              => $cartCheck['total_price'],
                    ]);
                });

                $order = $recentOrder->fresh(['items']);
                DB::table('payments')->where('order_id', $order->id)->delete();
            } else {
                if (!empty($customerPhone) && $customerPhone !== '081234567890') {
                    $oldPendingOrders = Order::where('customer_phone', $customerPhone)
                        ->where('order_source', 'whatsapp')
                        ->where('status', 'pending')
                        ->get();

                    foreach ($oldPendingOrders as $oldOrd) {
                        $oldOrd->update(['status' => 'cancelled']);
                        DB::table('payments')
                            ->where('order_id', $oldOrd->id)
                            ->where('status', 'pending')
                            ->update([
                                'status'     => 'expired',
                                'updated_at' => now(),
                            ]);
                        Cache::put("wa_notified_expired_order_{$oldOrd->id}", true, now()->addDays(7));
                    }
                }

                $order = DB::transaction(function () use ($branchInfo, $validItems, $cartCheck, $customerPhone) {
                    $nextQueueNumber = (int) Order::where('store_id', $branchInfo['store_id'])
                        ->where('cashier_session_id', $branchInfo['session_id'])
                        ->max('queue_number') + 1;

                    $uniqueOrderNumber = 'WA-' . now()->format('His') . strtoupper(Str::random(3));

                    $newOrder = Order::create([
                        'store_id'           => $branchInfo['store_id'],
                        'cashier_session_id' => $branchInfo['session_id'],
                        'cashier_id'         => $branchInfo['cashier_id'],
                        'promotion_id'       => $cartCheck['promotion_id'] ?? null,
                        'order_number'       => $uniqueOrderNumber,
                        'queue_number'       => $nextQueueNumber,
                        'subtotal'           => $cartCheck['subtotal'],
                        'discount'           => $cartCheck['discount'],
                        'tax'                => 0,
                        'total'              => $cartCheck['total_price'],
                        'customer_phone'     => $customerPhone,
                        'order_source'       => 'whatsapp',
                        'payment_method'     => 'qris',
                        'status'             => 'pending',
                    ]);

                    foreach ($validItems as $item) {
                        $newOrder->items()->create([
                            'product_id'   => $item['product_id'],
                            'product_name' => $item['product_name'],
                            'price'        => $item['price'],
                            'quantity'     => $item['quantity'],
                            'subtotal'     => $item['subtotal'],
                        ]);
                    }

                    return $newOrder->load('items');
                });
            }

            $expiredAt    = now()->addMinutes(15);
            $qrisImageUrl = null;
            $qrString     = null;
            $paymentId    = null;

            try {
                $payment      = $this->paymentService->createQrisPayment($order->fresh(['items']));
                $paymentId    = $payment->id ?? null;
                $qrisImageUrl = $payment->qr_url ?? null;
                $qrString     = $payment->qr_string ?? null;

                if (empty($qrisImageUrl) && !empty($payment->raw_response)) {
                    $rawArr = is_string($payment->raw_response)
                        ? json_decode($payment->raw_response, true)
                        : (array) $payment->raw_response;

                    if (!empty($rawArr['actions']) && is_array($rawArr['actions'])) {
                        foreach ($rawArr['actions'] as $act) {
                            if (!empty($act['url']) && str_contains($act['name'] ?? '', 'qr-code')) {
                                $qrisImageUrl = $act['url'];
                                break;
                            }
                        }
                    }
                    if (empty($qrString) && !empty($rawArr['qr_string'])) {
                        $qrString = $rawArr['qr_string'];
                    }
                }
            } catch (\Exception $payEx) {
                Log::warning('PaymentService createQrisPayment exception, mencoba direct Midtrans charge: ' . $payEx->getMessage());
            }

            if (empty($qrisImageUrl)) {
                $directMidtrans = $this->createDirectMidtransQris($order, $expiredAt);
                $qrisImageUrl   = $directMidtrans['qr_url'] ?? null;
                $qrString       = $directMidtrans['qr_string'] ?? $qrString;
                $paymentId      = $directMidtrans['payment_id'] ?? $paymentId;
            }

            if (empty($qrisImageUrl) && !empty($qrString)) {
                $qrisImageUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=400x400&data=' . urlencode($qrString);
            }

            $existingPaymentRow = DB::table('payments')->where('order_id', $order->id)->orderBy('id', 'desc')->first();
            if ($existingPaymentRow) {
                DB::table('payments')
                    ->where('id', $existingPaymentRow->id)
                    ->update([
                        'amount'     => $order->total,
                        'qr_url'     => $qrisImageUrl ?: $existingPaymentRow->qr_url,
                        'qr_string'  => $qrString ?: $existingPaymentRow->qr_string,
                        'expired_at' => $existingPaymentRow->expired_at ?: $expiredAt,
                        'updated_at' => now(),
                    ]);
            } else {
                DB::table('payments')->insert([
                    'order_id'       => $order->id,
                    'gateway'        => 'midtrans',
                    'gateway_ref_id' => $order->order_number,
                    'status'         => 'pending',
                    'amount'         => $order->total,
                    'qr_string'      => $qrString,
                    'qr_url'         => $qrisImageUrl,
                    'expired_at'     => $expiredAt,
                    'created_at'     => now(),
                    'updated_at'     => now(),
                ]);
            }

            Cache::put("wa_has_generated_qris_{$customerPhone}", $order->order_number, now()->addHours(6));
            $this->clearCustomerCartCache($customerPhone);

            $totalItemsCount = (int) $order->items->sum('quantity');

            return response()->json([
                'status'           => 'success',
                'order_id'         => $order->id,
                'order_number'     => $order->order_number,
                'queue_number'     => (int) $order->queue_number,
                'pickup_location'  => $branchInfo['branch_name'],
                'store_address'    => $branchInfo['address'],
                'branch_phone'     => $branchInfo['phone'],
                'total_items_qty'  => $totalItemsCount,
                'items_summary'    => $cartCheck['valid_items'],
                'subtotal_fmt'     => $cartCheck['subtotal_fmt'],
                'has_discount'     => $cartCheck['has_discount'],
                'discount_fmt'     => $cartCheck['discount_fmt'],
                'total_amount'     => $order->total,
                'total_amount_fmt' => 'Rp ' . number_format($order->total, 0, ',', '.'),
                'qris_url'         => $qrisImageUrl,
                'expired_at_wib'   => $expiredAt->timezone('Asia/Jakarta')->format('H:i') . ' WIB',
                'expiry_minutes'   => 15,
                'ai_instruction'   => "WAJIB tampilkan No. Order: {$order->order_number}, Cabang Pengambilan: {$branchInfo['branch_name']}, Total Bayar: Rp " . number_format($order->total, 0, ',', '.') . " ({$totalItemsCount} item), dan Tautan QRIS BARU: {$qrisImageUrl}. JANGAN PERNAH menggunakan link QRIS lama!",
            ], 200);
        } catch (\Exception $e) {
            Log::error('BotCustomer generateQris Error: ' . $e->getMessage());
            return response()->json([
                'status'  => 'error',
                'message' => 'Gagal menerbitkan QRIS: ' . $e->getMessage(),
            ], 200);
        } finally {
            optional($lock)->release();
        }
    }

    /**
     * Tool `check_payment_status`
     * Endpoint: GET/POST /api/v1/bot/customer/check-payment-status
     */
    public function checkPaymentStatus(Request $request)
    {
        $this->processPendingOrdersLifecycle();

        $customerPhone = $this->resolveCustomerPhone($request);
        $orderNumberIn = trim((string) ($request->input('order_number') ?? $request->query('order_number') ?? ''));

        if (in_array(strtoupper($orderNumberIn), ['AUTO', 'LATEST', 'NULL', 'UNDEFINED', '-'])) {
            $orderNumberIn = '';
        }

        $query = Order::where('order_source', 'whatsapp')->with(['items', 'store']);

        if ($orderNumberIn !== '') {
            $order = (clone $query)
                ->where('order_number', 'LIKE', '%' . $orderNumberIn . '%')
                ->latest('id')
                ->first();
        } else {
            $phoneVariants = $this->getPhoneVariants($customerPhone);
            $order = (clone $query)
                ->whereIn('customer_phone', $phoneVariants)
                ->latest('id')
                ->first();
        }

        if (!$order && !empty($customerPhone)) {
            $phoneVariants = $this->getPhoneVariants($customerPhone);
            $order = Order::where('order_source', 'whatsapp')
                ->whereIn('customer_phone', $phoneVariants)
                ->with(['items', 'store'])
                ->latest('id')
                ->first();
        }

        if (!$order) {
            return response()->json([
                'status'         => 'not_found',
                'message'        => 'Belum ditemukan data pesanan WhatsApp untuk nomor atau No. Order tersebut.',
                'ai_instruction' => 'Sampaikan dengan ramah bahwa belum ada pesanan aktif yang ditemukan. Jika pelanggan ingin membuat pesanan baru, silakan ketik PESAN.',
            ], 200);
        }

        $paymentRow  = DB::table('payments')->where('order_id', $order->id)->orderBy('id', 'desc')->first();
        $cashierUser = User::find($order->cashier_id);
        $branchLabel = $order->store?->name ?? 'Toko Utama';
        $branchLabel .= !empty($cashierUser?->branch_name) ? " - {$cashierUser->branch_name}" : ' - Cabang Utama';
        $branchAddr  = !empty($cashierUser?->address) ? $cashierUser->address : ($order->store?->address ?? '-');

        $queueNumber = (int) ($order->queue_number ?: 1);
        $totalFmt    = 'Rp ' . number_format((int) $order->total, 0, ',', '.');

        if ($order->status === 'paid' || ($paymentRow && $paymentRow->status === 'paid')) {
            if ($order->status !== 'paid') {
                $order->update([
                    'status'      => 'paid',
                    'paid_amount' => $order->total,
                    'paid_at'     => $paymentRow->paid_at ?? now(),
                ]);
            }
            $this->deductStockOnPaid($order);
            $this->pushPosFlutterNotification($order);
            $this->sendPaymentSuccessNotification($order->fresh(['items', 'store']));

            return response()->json([
                'status'          => 'paid',
                'payment_status'  => 'LUNAS / BERHASIL',
                'order_number'    => $order->order_number,
                'queue_number'    => $queueNumber,
                'pickup_location' => $branchLabel,
                'store_address'   => $branchAddr,
                'total_fmt'       => $totalFmt,
                'paid_at'         => $order->paid_at ? Carbon::parse($order->paid_at)->timezone('Asia/Jakarta')->format('d/m/Y H:i') . ' WIB' : now()->timezone('Asia/Jakarta')->format('d/m/Y H:i') . ' WIB',
                'items'           => $order->items->map(fn($i) => "{$i->product_name} (x{$i->quantity})")->values(),
                'ai_instruction'  => "Sampaikan dengan ramah bahwa pembayaran untuk No. Order *{$order->order_number}* SUDAH BERHASIL (LUNAS). Sebutkan No. Antrian: *{$queueNumber}* (angka saja tanpa huruf), Cabang Pengambilan: *{$branchLabel}*, dan Total: *{$totalFmt}*.",
            ], 200);
        }

        if ($order->status === 'cancelled' || ($paymentRow && $paymentRow->status === 'expired')) {
            return response()->json([
                'status'          => 'expired',
                'payment_status'  => 'KADALUWARSA / DIBATALKAN',
                'order_number'    => $order->order_number,
                'pickup_location' => $branchLabel,
                'total_fmt'       => $totalFmt,
                'ai_instruction'  => "Sampaikan bahwa waktu pembayaran QRIS (15 menit) untuk No. Order *{$order->order_number}* sudah habis/kadaluwarsa. Arahkan pelanggan mengetik *'PESAN'* jika ingin membuat pesanan baru.",
            ], 200);
        }

        return response()->json([
            'status'          => 'pending',
            'payment_status'  => 'BELUM DIBAYAR (MENUNGGU PEMBAYARAN)',
            'order_number'    => $order->order_number,
            'queue_number'    => $queueNumber,
            'pickup_location' => $branchLabel,
            'total_fmt'       => $totalFmt,
            'qris_url'        => $paymentRow->qr_url ?? null,
            'expired_at_wib'  => !empty($paymentRow?->expired_at) ? Carbon::parse($paymentRow->expired_at)->timezone('Asia/Jakarta')->format('H:i') . ' WIB' : '-',
            'ai_instruction'  => "Sampaikan bahwa untuk No. Order *{$order->order_number}* sebesar *{$totalFmt}* saat ini statusnya masih *Menunggu Pembayaran*. Tampilkan kembali tautan QRIS: " . ($paymentRow->qr_url ?? '-') . " agar pelanggan bisa menyelesaikan pembayaran.",
        ], 200);
    }

    /**
     * Menangkap secara otomatis item keranjang & pilihan cabang (baik saat pertama kali pilih cabang maupun saat Ubah Cabang)
     */
    private function captureCartItemsFromCustomerMessage(string $phone, string $message): void
    {
        $cleanMsg = trim($message);
        if ($cleanMsg === '') {
            return;
        }

        $lower = strtolower($cleanMsg);

        // Jika pelanggan mengetik "ubah cabang", tandai state ubah cabang & hapus pilihan cabang lama
        if (str_contains($lower, 'ubah cabang') || str_contains($lower, 'ganti cabang')) {
            Cache::put("wa_changing_branch_{$phone}", true, now()->addMinutes(30));
            Cache::forget("wa_selected_branch_{$phone}");
            Cache::forget("wa_resolved_branch_{$phone}");
            return;
        }

        // Saat pelanggan mengetik "cukup" / "selesai", siap memilih cabang
        if (in_array($lower, ['cukup', 'udah', 'sudah', 'selesai'])) {
            Cache::put("wa_selecting_branch_{$phone}", true, now()->addMinutes(30));
            return;
        }

        if (in_array($lower, ['ya', 'lanjut', 'lanjut bayar', 'bayar', 'batal', 'cancel', 'promo', 'menu'])) {
            return;
        }

        $currentAutoCart  = Cache::get("wa_auto_cart_{$phone}", []);
        $cachedRawItems   = Cache::get("wa_raw_cart_items_{$phone}", []);
        $validatedCart    = Cache::get("wa_validated_cart_{$phone}", []);
        $isChangingBranch = Cache::get("wa_changing_branch_{$phone}", false);
        $isSelectingBr    = Cache::get("wa_selecting_branch_{$phone}", false);

        $hasCartContext = !empty($currentAutoCart) || !empty($cachedRawItems) || !empty($validatedCart) || $isChangingBranch || $isSelectingBr;

        // Tangkap pilihan cabang (misal: "1", "2", "cabang 2", "cabang utama") jika pelanggan sudah punya item di keranjang / sedang memilih atau mengubah cabang
        if ($hasCartContext) {
            if (preg_match('/^(?:opsi|nomor|no|pilih|cabang)?\s*([1-9])$/i', $lower, $mBrNum)) {
                $chosenNum = $mBrNum[1];
                Cache::put("wa_selected_branch_{$phone}", $chosenNum, now()->addMinutes(30));
                Cache::put("wa_resolved_branch_{$phone}", $this->resolveBranchInfo($chosenNum), now()->addMinutes(30));
                Cache::forget("wa_changing_branch_{$phone}");
                Cache::forget("wa_selecting_branch_{$phone}");
                return;
            }

            if (str_contains($lower, 'cabang') || str_contains($lower, 'utama')) {
                Cache::put("wa_selected_branch_{$phone}", $cleanMsg, now()->addMinutes(30));
                Cache::put("wa_resolved_branch_{$phone}", $this->resolveBranchInfo($cleanMsg), now()->addMinutes(30));
                Cache::forget("wa_changing_branch_{$phone}");
                Cache::forget("wa_selecting_branch_{$phone}");
                return;
            }
        }

        // Tangkap nama produk & jumlah pesanan
        $products = Product::where('is_active', true)
            ->get()
            ->sortByDesc(fn($p) => strlen($p->name))
            ->values();

        $workText = $lower;
        $foundAny = false;

        foreach ($products as $prod) {
            $pNameLower = strtolower(trim($prod->name));
            if ($pNameLower === '') {
                continue;
            }

            $escaped = preg_quote($pNameLower, '/');

            if (preg_match('/' . $escaped . '(?:\s*[\(:=x\-\*]+\s*|\s+)(\d+)\b/i', $workText, $m1, PREG_OFFSET_CAPTURE)) {
                $qty = max(1, (int) $m1[1][0]);
                $currentAutoCart[$prod->id] = [
                    'product_name' => $prod->name,
                    'qty'          => $qty,
                ];
                $foundAny = true;
                $matchLen = strlen($m1[0][0]);
                $workText = substr_replace($workText, str_repeat(' ', $matchLen), $m1[0][1], $matchLen);
                continue;
            }

            if (preg_match('/\b(\d+)\s*(?:x|pcs|porsi|bungkus|item)?\s+' . $escaped . '/i', $workText, $m2, PREG_OFFSET_CAPTURE)) {
                $qty = max(1, (int) $m2[1][0]);
                $currentAutoCart[$prod->id] = [
                    'product_name' => $prod->name,
                    'qty'          => $qty,
                ];
                $foundAny = true;
                $matchLen = strlen($m2[0][0]);
                $workText = substr_replace($workText, str_repeat(' ', $matchLen), $m2[0][1], $matchLen);
                continue;
            }

            if (preg_match('/\b' . $escaped . '\b/i', $workText, $m3, PREG_OFFSET_CAPTURE)) {
                $currentAutoCart[$prod->id] = [
                    'product_name' => $prod->name,
                    'qty'          => 1,
                ];
                $foundAny = true;
                $matchLen = strlen($m3[0][0]);
                $workText = substr_replace($workText, str_repeat(' ', $matchLen), $m3[0][1], $matchLen);
            }
        }

        if ($foundAny) {
            Cache::put("wa_auto_cart_{$phone}", $currentAutoCart, now()->addMinutes(30));
        }
    }

    /**
     * Endpoint untuk sinkronisasi otomatis status pembayaran berhasil (paid) & kadaluwarsa (expired)
     * Endpoint: GET/POST /api/v1/bot/customer/sync-orders
     */
    public function syncPendingWhatsAppOrders()
    {
        $summary = $this->processPendingOrdersLifecycle();
        return response()->json([
            'status'  => 'success',
            'summary' => $summary,
        ], 200);
    }

    /**
     * Mengecek & memproses siklus hidup order WhatsApp (Lunas ke Pelanggan + Cabang + POS Kasir, serta QRIS Expired 15 menit)
     */
    public function processPendingOrdersLifecycle(): array
    {
        $paidNotified    = [];
        $expiredNotified = [];

        try {
            $pendingOrders = Order::where('order_source', 'whatsapp')
                ->where('status', 'pending')
                ->where('created_at', '>=', now()->subHours(24))
                ->get();

            foreach ($pendingOrders as $pendOrd) {
                $paymentRow = DB::table('payments')
                    ->where('order_id', $pendOrd->id)
                    ->orderBy('id', 'desc')
                    ->first();

                if ($paymentRow && $paymentRow->status === 'paid') {
                    $pendOrd->update([
                        'status'      => 'paid',
                        'paid_amount' => $pendOrd->total,
                        'paid_at'     => $paymentRow->paid_at ?? now(),
                    ]);
                    $this->deductStockOnPaid($pendOrd);
                    $this->pushPosFlutterNotification($pendOrd);
                    $this->sendPaymentSuccessNotification($pendOrd->fresh(['items', 'store']));
                    $paidNotified[] = $pendOrd->order_number;
                    continue;
                }

                $midtransServerKey = env('MIDTRANS_SERVER_KEY');
                if ($paymentRow && $paymentRow->gateway === 'midtrans' && !empty($midtransServerKey)) {
                    $refId   = $paymentRow->gateway_ref_id ?: $pendOrd->order_number;
                    $isProd  = filter_var(env('MIDTRANS_IS_PRODUCTION', false), FILTER_VALIDATE_BOOLEAN);
                    $baseUrl = $isProd ? 'https://api.midtrans.com/v2' : 'https://api.sandbox.midtrans.com/v2';

                    try {
                        $midRes = Http::withoutVerifying()
                            ->timeout(5)
                            ->withBasicAuth($midtransServerKey, '')
                            ->get("{$baseUrl}/{$refId}/status");

                        if ($midRes->successful()) {
                            $txStatus = $midRes->json('transaction_status');
                            if (in_array($txStatus, ['settlement', 'capture'])) {
                                DB::table('payments')->where('id', $paymentRow->id)->update([
                                    'status'     => 'paid',
                                    'paid_at'    => now(),
                                    'updated_at' => now(),
                                ]);
                                $pendOrd->update([
                                    'status'      => 'paid',
                                    'paid_amount' => $pendOrd->total,
                                    'paid_at'     => now(),
                                ]);
                                $this->deductStockOnPaid($pendOrd);
                                $this->pushPosFlutterNotification($pendOrd);
                                $this->sendPaymentSuccessNotification($pendOrd->fresh(['items', 'store']));
                                $paidNotified[] = $pendOrd->order_number;
                                continue;
                            } elseif (in_array($txStatus, ['expire', 'cancel', 'deny'])) {
                                DB::table('payments')->where('id', $paymentRow->id)->update([
                                    'status'     => 'expired',
                                    'updated_at' => now(),
                                ]);
                                $pendOrd->update(['status' => 'cancelled']);
                                $this->sendPaymentExpiredNotification($pendOrd->fresh(['items', 'store']));
                                $expiredNotified[] = $pendOrd->order_number;
                                continue;
                            }
                        }
                    } catch (\Exception $e) {
                        // Lanjut ke pengecekan waktu kadaluwarsa lokal di bawah
                    }
                }

                $isExpiredByTime = false;
                if ($paymentRow && !empty($paymentRow->expired_at)) {
                    $isExpiredByTime = Carbon::parse($paymentRow->expired_at)->isPast();
                } else {
                    $isExpiredByTime = Carbon::parse($pendOrd->created_at)->addMinutes(15)->isPast();
                }

                if ($isExpiredByTime || ($paymentRow && $paymentRow->status === 'expired')) {
                    if ($paymentRow && $paymentRow->status === 'pending') {
                        DB::table('payments')->where('id', $paymentRow->id)->update([
                            'status'     => 'expired',
                            'updated_at' => now(),
                        ]);
                    }
                    $pendOrd->update(['status' => 'cancelled']);
                    $this->sendPaymentExpiredNotification($pendOrd->fresh(['items', 'store']));
                    $expiredNotified[] = $pendOrd->order_number;
                }
            }

            $recentlyPaidOrders = Order::where('order_source', 'whatsapp')
                ->where('status', 'paid')
                ->where('updated_at', '>=', now()->subHours(2))
                ->get();

            foreach ($recentlyPaidOrders as $paidOrd) {
                $this->deductStockOnPaid($paidOrd);
                $this->pushPosFlutterNotification($paidOrd);
                if (!Cache::has("wa_notified_paid_order_{$paidOrd->id}")) {
                    $this->sendPaymentSuccessNotification($paidOrd->fresh(['items', 'store']));
                    $paidNotified[] = $paidOrd->order_number;
                }
            }

            $recentlyExpiredOrders = Order::where('order_source', 'whatsapp')
                ->where('status', 'cancelled')
                ->where('updated_at', '>=', now()->subHours(2))
                ->get();

            foreach ($recentlyExpiredOrders as $expOrd) {
                $pay = DB::table('payments')->where('order_id', $expOrd->id)->orderBy('id', 'desc')->first();
                if ($pay && $pay->status === 'expired' && !Cache::has("wa_notified_expired_order_{$expOrd->id}")) {
                    $this->sendPaymentExpiredNotification($expOrd->fresh(['items', 'store']));
                    $expiredNotified[] = $expOrd->order_number;
                }
            }
        } catch (\Exception $e) {
            Log::error('processPendingOrdersLifecycle Error: ' . $e->getMessage());
        }

        // POSISI YANG BENAR (DI LUAR LOOP, SEBELUM RETURN PALING AKHIR):
        // Cek otomatis apakah ada stok produk yang menipis & kirim WA ke Owner
        try {
            app(\App\Http\Controllers\Api\V1\BotOwnerController::class)->checkAndNotifyLowStockToOwner();
        } catch (\Throwable $e) {
            Log::warning('Auto Low Stock Check Warning: ' . $e->getMessage());
        }

        return [
            'paid_notified'    => $paidNotified,
            'expired_notified' => $expiredNotified,
        ];
    }

    /**
     * MENGIRIM SATU PESAN TUNGGAL SAAT PEMBAYARAN BERHASIL:
     * "✅ PEMBAYARAN BERHASIL (STRUK ORDER)" dengan No. Antrian angka saja sesuai database.
     */
    public function sendPaymentSuccessNotification(Order $order): array
    {
        $this->pushPosFlutterNotification($order);

        if (!Cache::add("wa_notified_paid_order_{$order->id}", true, now()->addDays(7))) {
            return ['status' => 'already_notified', 'order_number' => $order->order_number];
        }

        if (!empty($order->customer_phone)) {
            $cleanCustPhone = $this->toLocalPhone((string) $order->customer_phone);
            $this->clearCustomerCartCache($cleanCustPhone);
            $this->incrementCustomerSessionVersion($cleanCustPhone);
            Cache::forget("wa_has_generated_qris_{$cleanCustPhone}");
        }

        $orderItems = DB::table('order_items')->where('order_id', $order->id)->get();
        $store      = Store::find($order->store_id);

        $qNum = $order->queue_number;
        if (empty($qNum)) {
            $qNum = Order::where('store_id', $order->store_id)
                ->where('cashier_session_id', $order->cashier_session_id)
                ->where('status', 'paid')
                ->where('id', '<=', $order->id)
                ->count();
        }

        // Angka murni sesuai database tanpa tambahan A-00 / AAA
        $queueFormatted = (string) max(1, (int) $qNum);
        $totalQty       = (int) $orderItems->sum('quantity');

        $cashierUser = User::find($order->cashier_id);
        $branchLabel = $store?->name ?? 'Toko Utama';
        if (!empty($cashierUser?->branch_name)) {
            $branchLabel = "{$branchLabel} - {$cashierUser->branch_name}";
        } else {
            $branchLabel = "{$branchLabel} - Cabang Utama";
        }

        $branchAddress = !empty($cashierUser?->address)
            ? $cashierUser->address
            : ($store?->address ?? '-');

        $branchPhone = $this->toLocalPhone((string) ($cashierUser?->phone ?: ($store?->phone ?? '')));

        $itemLines = "";
        foreach ($orderItems as $oi) {
            $itemLines .= "• {$oi->product_name} (x{$oi->quantity}) : Rp " . number_format((int) $oi->subtotal, 0, ',', '.') . "\n";
        }

        $discountLine = $order->discount > 0
            ? "Potongan Promo: -Rp " . number_format((int) $order->discount, 0, ',', '.') . "\n"
            : "";

        $paidTime = $order->paid_at
            ? Carbon::parse($order->paid_at)->timezone('Asia/Jakarta')->format('d/m/Y H:i')
            : now()->timezone('Asia/Jakarta')->format('d/m/Y H:i');

        // 1. SATU PESAN STRUK ORDER LUNAS UNTUK PELANGGAN
        $customerReceiptText = "✅ *PEMBAYARAN BERHASIL (STRUK ORDER)*\n"
            . "Terima kasih Kak! Pembayaran QRIS Anda telah berhasil kami terima.\n\n"
            . "🔢 *No. Antrian:* *{$queueFormatted}*\n"
            . "🧾 *No. Order:* *{$order->order_number}*\n"
            . "📍 *Cabang Pengambilan:* *{$branchLabel}*\n"
            . "🏠 *Alamat Cabang:* {$branchAddress}\n"
            . "🕒 *Waktu Lunas:* {$paidTime} WIB\n"
            . "------------------------\n"
            . "*Rincian Pesanan ({$totalQty} item):*\n"
            . $itemLines
            . "------------------------\n"
            . $discountLine
            . "*Total: Rp " . number_format((int) $order->total, 0, ',', '.') . "*\n\n"
            . "Pesanan Kakak sedang disiapkan di cabang *{$branchLabel}*. Mohon tunjukkan pesan ini dan sebutkan *No. Antrian {$queueFormatted}* saat mengambil pesanan ya Kak! 🙏\n\n"
            . "_Ingin memesan lagi? Silakan ketik *'PESAN'* kapan saja!_";

        $customerRes = [];
        if (!empty($order->customer_phone)) {
            $customerRes = $this->sendFonnteMedia($this->toLocalPhone((string) $order->customer_phone), $customerReceiptText);
        }

        // 2. SATU PESAN GABUNGAN UNTUK WHATSAPP CABANG KASIR YANG DIPILIH
        $branchRes = [];
        if (!empty($branchPhone)) {
            $branchNotifText = "🔔 *PESANAN WHATSAPP BARU (LUNAS)*\n\n"
                . "🔢 *No. Antrian:* *{$queueFormatted}*\n"
                . "🧾 *No. Order:* *{$order->order_number}*\n"
                . "📱 *No. WA Pelanggan:* {$order->customer_phone}\n"
                . "📍 *Cabang Pengambilan:* {$branchLabel}\n"
                . "🕒 *Waktu Lunas:* {$paidTime} WIB\n"
                . "------------------------\n"
                . "*Rincian Pesanan ({$totalQty} item):*\n"
                . $itemLines
                . "------------------------\n"
                . $discountLine
                . "*Total: Rp " . number_format((int) $order->total, 0, ',', '.') . "*";

            $branchRes = $this->sendFonnteMedia($branchPhone, $branchNotifText);
        }

        return [
            'status'            => 'sent',
            'customer_response' => $customerRes,
            'branch_phone'      => $branchPhone,
            'branch_response'   => $branchRes,
        ];
    }

    /**
     * MENGIRIM NOTIFIKASI QRIS KADALUWARSA (EXPIRED > 15 MENIT) KE PELANGGAN
     */
    public function sendPaymentExpiredNotification(Order $order): array
    {
        if (!Cache::add("wa_notified_expired_order_{$order->id}", true, now()->addDays(7))) {
            return ['status' => 'already_notified', 'order_number' => $order->order_number];
        }

        if (!empty($order->customer_phone)) {
            $cleanCustPhone = $this->toLocalPhone((string) $order->customer_phone);
            $this->clearCustomerCartCache($cleanCustPhone);
            $this->incrementCustomerSessionVersion($cleanCustPhone);
            Cache::forget("wa_has_generated_qris_{$cleanCustPhone}");
        }

        $order->loadMissing(['items', 'store']);

        if (empty($order->customer_phone)) {
            return ['status' => 'skipped', 'reason' => 'no customer phone'];
        }

        $cashierUser = User::find($order->cashier_id);
        $branchLabel = !empty($cashierUser?->branch_name)
            ? "{$order->store?->name} - {$cashierUser->branch_name}"
            : ($order->store?->name ? "{$order->store->name} - Cabang Utama" : 'Cabang Utama');

        $expiredText = "⏰ *WAKTU PEMBAYARAN QRIS KADALUWARSA*\n\n"
            . "Halo Kak, mohon maaf kode QRIS untuk pesanan berikut telah melewati batas waktu pembayaran (15 menit):\n\n"
            . "• No. Order: *{$order->order_number}*\n"
            . "• Cabang: *{$branchLabel}*\n"
            . "• Total: *Rp " . number_format((int) $order->total, 0, ',', '.') . "*\n"
            . "• Status: *KADALUWARSA / DIBATALKAN OTOMATIS*\n\n"
            . "Kode QRIS tersebut sudah tidak dapat digunakan lagi. Jika Kakak masih ingin memesan, silakan ketik *'PESAN'* untuk membuat pesanan dan kode QRIS yang baru ya Kak! 🙏";

        return $this->sendFonnteMedia($this->toLocalPhone((string) $order->customer_phone), $expiredText);
    }

    /**
     * Menghitung dan memvalidasi keranjang belanja secara terpusat
     */
    private function buildValidatedCartData(array $branchInfo, array $itemsList): array
    {
        $mergedByProductId = [];
        $removedItems      = [];

        foreach ($itemsList as $reqItem) {
            $nameQuery = trim((string) ($reqItem['product_name'] ?? $reqItem['name'] ?? ''));
            $qty       = max(1, (int) ($reqItem['qty'] ?? $reqItem['quantity'] ?? 1));

            if ($nameQuery === '') {
                continue;
            }

            $product        = $this->findProductByName($nameQuery);
            $availableStock = (int) ($product?->stock?->quantity ?? 0);

            if (!$product || $availableStock <= 0) {
                $removedItems[] = [
                    'requested_name' => $nameQuery,
                    'reason'         => "Menu '{$nameQuery}' sedang habis atau tidak ditemukan di daftar menu.",
                ];
                continue;
            }

            $pid         = $product->id;
            $existingQty = $mergedByProductId[$pid]['quantity'] ?? 0;
            $newTotalQty = $existingQty + $qty;

            if ($availableStock < $newTotalQty) {
                $removedItems[] = [
                    'requested_name' => $product->name,
                    'reason'         => "Stok {$product->name} tidak mencukupi untuk {$newTotalQty} pcs (sisa stok: {$availableStock} pcs).",
                ];
                continue;
            }

            $lineSubtotal = (int) $product->price * $newTotalQty;
            $mergedByProductId[$pid] = [
                'product_id'   => $product->id,
                'category'     => $product->category?->name ?? 'Menu Utama',
                'product_name' => $product->name,
                'price'        => (int) $product->price,
                'price_fmt'    => 'Rp ' . number_format((int) $product->price, 0, ',', '.'),
                'quantity'     => $newTotalQty,
                'subtotal'     => $lineSubtotal,
                'subtotal_fmt' => 'Rp ' . number_format($lineSubtotal, 0, ',', '.'),
            ];
        }

        $validItems    = array_values($mergedByProductId);
        $subtotal      = (int) collect($validItems)->sum('subtotal');
        $totalItemsQty = (int) collect($validItems)->sum('quantity');

        $today            = Carbon::now('Asia/Jakarta')->toDateString();
        $discountAmount   = 0;
        $appliedPromoName = null;
        $appliedPromoId   = null;

        $activePromos = Promotion::with('products')
            ->where('is_active', true)
            ->whereNotNull('start_date')
            ->whereNotNull('end_date')
            ->whereDate('start_date', '<=', $today)
            ->whereDate('end_date', '>=', $today)
            ->get()
            ->filter(fn(Promotion $p) => $p->isCurrentlyActive());

        foreach ($activePromos as $promo) {
            if ($subtotal <= 0) {
                continue;
            }

            $minPurchase    = (int) ($promo->min_purchase ?? 0);
            $isProductScope = in_array(strtolower((string) $promo->scope), ['product', 'products', 'specific_product', 'produk_tertentu']);
            $isPercentage   = in_array(strtolower((string) $promo->type), ['percentage', 'percent', 'persen']);

            $eligibleSubtotal = $subtotal;
            if ($isProductScope) {
                $eligibleProductIds = $promo->products->pluck('id')->map(fn($id) => (int) $id)->toArray();

                $eligibleSubtotal = (int) collect($validItems)
                    ->whereIn('product_id', $eligibleProductIds)
                    ->sum('subtotal');

                if ($eligibleSubtotal <= 0 || $subtotal < $minPurchase) {
                    continue;
                }
            } else {
                if ($subtotal < $minPurchase) {
                    continue;
                }
            }

            $calcDisc = $isPercentage
                ? (int) round($eligibleSubtotal * ((float) $promo->value / 100))
                : (int) $promo->value;

            if ($isPercentage && !empty($promo->max_discount) && (int) $promo->max_discount > 0) {
                $calcDisc = min($calcDisc, (int) $promo->max_discount);
            }

            $calcDisc = min($calcDisc, $eligibleSubtotal);

            if ($calcDisc > $discountAmount) {
                $discountAmount   = $calcDisc;
                $appliedPromoName = $promo->name;
                $appliedPromoId   = $promo->id;
            }
        }

        $grandTotal  = max(0, $subtotal - $discountAmount);
        $hasDiscount = $discountAmount > 0;

        $itemLinesText = "";
        foreach ($validItems as $vi) {
            $itemLinesText .= "- {$vi['product_name']} (x{$vi['quantity']}) : {$vi['subtotal_fmt']}\n";
        }

        $confirmationPreview = "📍 *Cabang Pengambilan:* {$branchInfo['branch_name']}\n"
            . "🏠 *Alamat:* {$branchInfo['address']}\n\n"
            . "🛒 *Rincian Pesanan ({$totalItemsQty} item):*\n"
            . $itemLinesText . "\n";

        if ($hasDiscount) {
            $confirmationPreview .= "💵 *Subtotal:* Rp " . number_format($subtotal, 0, ',', '.') . "\n"
                . "🏷️ *Diskon Promo ({$appliedPromoName}):* -Rp " . number_format($discountAmount, 0, ',', '.') . "\n";
        }

        $confirmationPreview .= "💰 *Total Harga:* *Rp " . number_format($grandTotal, 0, ',', '.') . "*\n\n"
            . "Silakan balas *'LANJUT'* untuk melakukan pembayaran QRIS, *'UBAH CABANG'* jika ingin mengganti lokasi cabang pengambilan, atau *'BATAL'* untuk membatalkan pesanan.";

        return [
            'status'               => 'success',
            'store_id'             => $branchInfo['branch_id'],
            'real_store_id'        => $branchInfo['store_id'],
            'session_id'           => $branchInfo['session_id'],
            'cashier_id'           => $branchInfo['cashier_id'],
            'pickup_location'      => $branchInfo['branch_name'],
            'store_address'        => $branchInfo['address'],
            'branch_phone'         => $branchInfo['phone'],
            'total_items_qty'      => $totalItemsQty,
            'valid_items'          => $validItems,
            'removed_items'        => $removedItems,
            'subtotal'             => $subtotal,
            'subtotal_fmt'         => 'Rp ' . number_format($subtotal, 0, ',', '.'),
            'has_discount'         => $hasDiscount,
            'promotion_id'         => $appliedPromoId,
            'applied_promo'        => $appliedPromoName,
            'discount'             => $discountAmount,
            'discount_fmt'         => $hasDiscount ? ('Rp ' . number_format($discountAmount, 0, ',', '.')) : null,
            'total_price'          => $grandTotal,
            'total_price_fmt'      => 'Rp ' . number_format($grandTotal, 0, ',', '.'),
            'confirmation_message' => $confirmationPreview,
            'next_step_options'    => "Silakan balas 'LANJUT' untuk melakukan pembayaran QRIS, 'UBAH CABANG' jika ingin mengganti lokasi cabang pengambilan, atau 'BATAL' untuk membatalkan pesanan.",
        ];
    }

    private function mergeRawItemLists(array $listA, array $listB): array
    {
        $map = [];
        foreach ($listA as $item) {
            $name = trim((string) ($item['product_name'] ?? $item['name'] ?? ''));
            $qty  = max(1, (int) ($item['qty'] ?? $item['quantity'] ?? 1));
            if ($name !== '') {
                $prod = $this->findProductByName($name);
                $key  = $prod ? ('id_' . $prod->id) : strtolower($name);
                $map[$key] = [
                    'product_name' => $prod ? $prod->name : $name,
                    'qty'          => $qty,
                ];
            }
        }

        foreach ($listB as $item) {
            $name = trim((string) ($item['product_name'] ?? $item['name'] ?? ''));
            $qty  = max(1, (int) ($item['qty'] ?? $item['quantity'] ?? 1));
            if ($name !== '') {
                $prod = $this->findProductByName($name);
                $key  = $prod ? ('id_' . $prod->id) : strtolower($name);
                if (isset($map[$key])) {
                    $map[$key]['qty'] = max($map[$key]['qty'], $qty);
                } else {
                    $map[$key] = [
                        'product_name' => $prod ? $prod->name : $name,
                        'qty'          => $qty,
                    ];
                }
            }
        }

        return array_values($map);
    }

    private function createDirectMidtransQris(Order $order, Carbon $expiredAt): array
    {
        $serverKey = trim((string) env('MIDTRANS_SERVER_KEY', ''));
        $isProd    = filter_var(env('MIDTRANS_IS_PRODUCTION', false), FILTER_VALIDATE_BOOLEAN);
        $chargeUrl = $isProd
            ? 'https://api.midtrans.com/v2/charge'
            : 'https://api.sandbox.midtrans.com/v2/charge';

        $qrUrl    = null;
        $qrString = null;
        $rawJson  = null;

        if (!empty($serverKey)) {
            try {
                $payload = [
                    'payment_type'        => 'qris',
                    'transaction_details' => [
                        'order_id'     => $order->order_number,
                        'gross_amount' => (int) $order->total,
                    ],
                    'qris' => [
                        'acquirer' => 'gopay',
                    ],
                ];

                $res = Http::withoutVerifying()
                    ->timeout(15)
                    ->withBasicAuth($serverKey, '')
                    ->withHeaders([
                        'Accept'       => 'application/json',
                        'Content-Type' => 'application/json',
                    ])
                    ->post($chargeUrl, $payload);

                $rawJson = $res->body();
                $data    = $res->json() ?? [];

                if (!empty($data['actions']) && is_array($data['actions'])) {
                    foreach ($data['actions'] as $act) {
                        if (!empty($act['url']) && str_contains($act['name'] ?? '', 'qr-code')) {
                            $qrUrl = $act['url'];
                            break;
                        }
                    }
                }
                $qrString = $data['qr_string'] ?? null;
            } catch (\Exception $e) {
                Log::error('Direct Midtrans Charge Error: ' . $e->getMessage());
            }
        }

        if (empty($qrString)) {
            $qrString = "00020101021226590014ID.CO.GOPAY.WWW011893600914{$order->order_number}520458125303360540" . strlen((string) $order->total) . "{$order->total}5802ID5915POS_TOKO_QRIS6008SEMARANG6304ABCD";
        }
        if (empty($qrUrl)) {
            $qrUrl = 'https://api.qrserver.com/v1/create-qr-code/?size=400x400&data=' . urlencode($qrString);
        }

        $existing = DB::table('payments')->where('order_id', $order->id)->orderBy('id', 'desc')->first();
        if ($existing) {
            DB::table('payments')->where('id', $existing->id)->update([
                'gateway_ref_id' => $order->order_number,
                'amount'         => (int) $order->total,
                'qr_string'      => $qrString,
                'qr_url'         => $qrUrl,
                'raw_response'   => $rawJson ?: $existing->raw_response,
                'expired_at'     => $expiredAt,
                'updated_at'     => now(),
            ]);
            $paymentId = $existing->id;
        } else {
            $paymentId = DB::table('payments')->insertGetId([
                'order_id'       => $order->id,
                'gateway'        => 'midtrans',
                'gateway_ref_id' => $order->order_number,
                'status'         => 'pending',
                'amount'         => (int) $order->total,
                'qr_string'      => $qrString,
                'qr_url'         => $qrUrl,
                'raw_response'   => $rawJson,
                'expired_at'     => $expiredAt,
                'created_at'     => now(),
                'updated_at'     => now(),
            ]);
        }

        return [
            'payment_id' => $paymentId,
            'qr_url'     => $qrUrl,
            'qr_string'  => $qrString,
        ];
    }

    private function deductStockOnPaid(Order $order): void
    {
        if (!Cache::add("wa_stock_deducted_order_{$order->id}", true, now()->addDays(7))) {
            return;
        }

        // Cek juga di tabel stock_movements agar tidak pernah terpotong dua kali
        if (Schema::hasTable('stock_movements')) {
            $alreadyMoved = DB::table('stock_movements')
                ->where('reference_type', 'order')
                ->where('reference_id', $order->id)
                ->exists();
            if ($alreadyMoved) {
                return;
            }
        }

        $orderItems = DB::table('order_items')->where('order_id', $order->id)->get();
        DB::transaction(function () use ($order, $orderItems) {
            foreach ($orderItems as $item) {
                $product = Product::with('stock')->find($item->product_id);
                if ($product && $product->stock) {
                    $before = (int) $product->stock->quantity;
                    $after  = max(0, $before - (int) $item->quantity);
                    $product->stock->update(['quantity' => $after]);

                    if (Schema::hasTable('stock_movements')) {
                        DB::table('stock_movements')->insert([
                            'product_id'      => $product->id,
                            'type'            => 'out',
                            'quantity'        => (int) $item->quantity,
                            'quantity_before' => $before,
                            'quantity_after'  => $after,
                            'reference_type'  => 'order',
                            'reference_id'    => $order->id,
                            'note'            => "Penjualan WhatsApp ({$order->order_number})",
                            'created_by'      => $order->cashier_id,
                            'created_at'      => now(),
                            'updated_at'      => now(),
                        ]);
                    }
                }
            }
        });
    }

    /**
     * Menyimpan antrean ID order WhatsApp yang sudah lunas HANYA untuk kasir cabang yang dipilih (`cashier_id`)
     */
    private function pushPosFlutterNotification(Order $order): void
    {
        if (!empty($order->cashier_id)) {
            $cashierKey = "pos_wa_paid_orders_cashier_{$order->cashier_id}";
            $cOrderIds  = Cache::get($cashierKey, []);
            if (!in_array($order->id, $cOrderIds)) {
                $cOrderIds[] = $order->id;
                Cache::put($cashierKey, $cOrderIds, now()->addHours(6));
            }
        }
    }

    /**
     * Dipanggil oleh Flutter `_pollWhatsAppPaidOrders()` setiap 4 detik.
     * HANYA mengirimkan notifikasi ke kasir cabang yang dipilih (`cashier_id === $user->id`),
     * dan TIDAK menampilkan notifikasi di sisi Owner.
     */
    public function pollPaidWhatsAppOrders(Request $request)
    {
        $this->processPendingOrdersLifecycle();

        $user = $request->user();

        // JANGAN tampilkan notifikasi pembayaran kasir di sisi Owner!
        if (!$user || $user->hasRole('owner')) {
            return response()->json([
                'data' => [
                    'order_ids' => [],
                ],
            ]);
        }

        // 1. Ambil dari antrean cache khusus milik kasir cabang yang sedang login
        $cashierKey = "pos_wa_paid_orders_cashier_{$user->id}";
        $queuedIds  = Cache::pull($cashierKey, []);

        // 2. Cek juga order WhatsApp yang baru lunas (15 menit terakhir) khusus untuk cashier_id yang sedang login
        $recentPaidIds = Order::where('order_source', 'whatsapp')
            ->where('status', 'paid')
            ->where('cashier_id', $user->id)
            ->where('updated_at', '>=', now()->subMinutes(15))
            ->pluck('id')
            ->toArray();

        $allCandidateIds = array_unique(array_merge($queuedIds, $recentPaidIds));

        $finalOrderIds = [];
        foreach ($allCandidateIds as $oid) {
            $oid = (int) $oid;
            $shownKey = "pos_wa_banner_shown_user_{$user->id}_order_{$oid}";
            if (Cache::add($shownKey, true, now()->addDays(7))) {
                $finalOrderIds[] = $oid;
            }
        }

        return response()->json([
            'data' => [
                'order_ids' => array_values($finalOrderIds),
            ],
        ]);
    }

    /**
     * Mengambil daftar cabang yang sedang buka.
     * PENTING: field `store_id` diisi dengan nomor opsi cabang ($idx + 1, yaitu 1, 2, dst)
     * agar saat AI Agent mengirim `store_id` ke `calculate_cart`, nilainya sesuai dengan pilihan cabang (1 atau 2)!
     */
    private function getOpenBranchesList(): array
    {
        $openSessions = CashierSession::where('status', 'open')
            ->whereNull('closed_at')
            ->orderBy('opened_at', 'desc')
            ->get()
            ->unique('user_id')
            ->sortBy('user_id')
            ->values();

        $openBranches = [];
        foreach ($openSessions as $idx => $session) {
            $store       = Store::find($session->store_id) ?? Store::first();
            $cashierUser = User::find($session->user_id);

            $storeBaseName = $store?->name ?? 'Toko Utama';
            if (!empty($cashierUser?->branch_name)) {
                $branchName = "{$storeBaseName} - {$cashierUser->branch_name}";
            } else {
                $branchName = "{$storeBaseName} - Cabang Utama";
            }

            $address = !empty($cashierUser?->address)
                ? $cashierUser->address
                : ($store?->address ?? '-');

            $optionNum = $idx + 1;

            $openBranches[] = [
                'option_number' => $optionNum,
                'branch_id'     => $optionNum,
                'store_id'      => $optionNum, // Nomor urut cabang (1 atau 2) agar AI tidak salah mengirim store_id=1 untuk Cabang 2
                'db_store_id'   => $store?->id ?? 1,
                'store_name'    => $branchName,
                'raw_branch'    => $cashierUser?->branch_name ?: 'Cabang Utama',
                'address'       => $address,
                'phone'         => $cashierUser?->phone ?: ($store?->phone ?? '-'),
                'cashier_id'    => $session->user_id,
                'cashier_name'  => $cashierUser?->name ?? 'Kasir',
                'session_id'    => $session->id,
            ];
        }

        return $openBranches;
    }

    private function resolveBranchInfo($branchInput): array
    {
        $openBranches = $this->getOpenBranchesList();

        if (!empty($openBranches)) {
            $rawInput = trim((string) $branchInput);

            if (str_contains($rawInput, '%')) {
                $rawInput = urldecode($rawInput);
            }
            $rawInput = str_replace('_', ' ', $rawInput);

            if ($rawInput !== '' && strtoupper($rawInput) !== 'AUTO') {
                // 1. Jika input murni angka ("1", "2")
                if (is_numeric($rawInput)) {
                    $num = (int) $rawInput;
                    foreach ($openBranches as $b) {
                        if ((int) $b['option_number'] === $num) {
                            return $this->formatBranchReturn($b);
                        }
                    }
                    foreach ($openBranches as $b) {
                        if ((int) $b['session_id'] === $num || (int) $b['cashier_id'] === $num) {
                            return $this->formatBranchReturn($b);
                        }
                    }
                }

                // 2. Jika input berupa teks ("cabang 2", "cabang utama", dst)
                $search = strtolower($rawInput);

                if (preg_match('/(\d+)/', $search, $mNum)) {
                    $extractedNum = (int) $mNum[1];
                    foreach ($openBranches as $b) {
                        if ((int) $b['option_number'] === $extractedNum || str_contains(strtolower($b['raw_branch'] ?? ''), (string) $extractedNum)) {
                            return $this->formatBranchReturn($b);
                        }
                    }
                }

                foreach ($openBranches as $b) {
                    $sName = strtolower($b['store_name']);
                    $rName = strtolower($b['raw_branch'] ?? '');
                    $cName = strtolower($b['cashier_name'] ?? '');
                    $addr  = strtolower($b['address'] ?? '');

                    if (
                        ($rName !== '' && str_contains($search, $rName)) ||
                        ($rName !== '' && str_contains($rName, $search)) ||
                        str_contains($sName, $search) ||
                        ($cName !== '' && str_contains($cName, $search)) ||
                        ($addr !== '-' && str_contains($addr, $search))
                    ) {
                        return $this->formatBranchReturn($b);
                    }
                }
            }

            return $this->formatBranchReturn($openBranches[0]);
        }

        $store = Store::where('is_active', true)->first() ?? Store::first();
        return [
            'branch_id'   => 1,
            'store_id'    => $store?->id ?? 1,
            'session_id'  => null,
            'cashier_id'  => null,
            'branch_name' => $store?->name ?? 'Cabang Utama',
            'address'     => $store?->address ?? '-',
            'phone'       => $store?->phone ?? '-',
        ];
    }

    private function formatBranchReturn(array $b): array
    {
        return [
            'branch_id'   => $b['option_number'],
            'store_id'    => $b['db_store_id'],
            'session_id'  => $b['session_id'],
            'cashier_id'  => $b['cashier_id'],
            'branch_name' => $b['store_name'],
            'address'     => $b['address'],
            'phone'       => $b['phone'],
        ];
    }

    private function resolveCustomerPhone(Request $request): string
    {
        $rawPhone   = (string) ($request->input('customer_phone') ?? $request->query('customer_phone') ?? '');
        $cleanPhone = $this->toLocalPhone($rawPhone);

        if (empty($cleanPhone) || $cleanPhone === '081234567890' || strlen($cleanPhone) < 9) {
            $cleanPhone = Cache::get('wa_last_customer_phone', '081234567890');
        }
        return $cleanPhone;
    }

    private function clearCustomerCartCache(string $phone): void
    {
        Cache::forget("wa_validated_cart_{$phone}");
        Cache::forget("wa_raw_cart_items_{$phone}");
        Cache::forget("wa_auto_cart_{$phone}");
        Cache::forget("wa_selected_branch_{$phone}");
        Cache::forget("wa_resolved_branch_{$phone}");
        Cache::forget("wa_changing_branch_{$phone}");
        Cache::forget("wa_selecting_branch_{$phone}");
        Cache::forget("wa_calc_time_{$phone}");
    }

    private function incrementCustomerSessionVersion(string $phone): void
    {
        $ver = (int) Cache::get("wa_session_ver_{$phone}", 1) + 1;
        Cache::put("wa_session_ver_{$phone}", $ver, now()->addDays(7));
    }

    private function findProductByName(string $nameQuery): ?Product
    {
        $clean = str_replace(['_', '-'], ' ', trim($nameQuery));
        $clean = preg_replace('/^(?:pesan|beli|order|mau|tambah)\s+/i', '', $clean);
        $clean = trim($clean, " \t\n\r\0\x0B\"'[]{}()");

        if ($clean === '') {
            return null;
        }

        $product = Product::where('is_active', true)
            ->where('name', 'LIKE', '%' . $clean . '%')
            ->with(['stock', 'category'])
            ->first();

        if ($product) {
            return $product;
        }

        $allProducts = Product::where('is_active', true)->with(['stock', 'category'])->get();
        foreach ($allProducts as $prod) {
            if (stripos($clean, $prod->name) !== false || stripos($prod->name, $clean) !== false) {
                return $prod;
            }
        }

        return null;
    }

    private function parseItemsInput($itemsRaw): array
    {
        if (is_array($itemsRaw) && !empty($itemsRaw)) {
            return $itemsRaw;
        }

        if (is_string($itemsRaw)) {
            $trimmed = trim($itemsRaw);

            for ($i = 0; $i < 3; $i++) {
                if (str_contains($trimmed, '%')) {
                    $trimmed = urldecode($trimmed);
                }
            }

            $trimmed = trim(stripslashes($trimmed));

            if ($trimmed === '' || $trimmed === '[]' || strtoupper($trimmed) === 'AUTO') {
                return [];
            }

            $decoded = json_decode($trimmed, true);
            if (!is_array($decoded) && str_contains($trimmed, "'")) {
                $decoded = json_decode(str_replace("'", '"', $trimmed), true);
            }

            if (is_array($decoded) && !empty($decoded)) {
                $normalized = [];
                foreach ($decoded as $k => $v) {
                    if (is_array($v)) {
                        $pName = $v['product_name'] ?? $v['name'] ?? $v['menu'] ?? $v['item'] ?? '';
                        $pQty  = $v['qty'] ?? $v['quantity'] ?? $v['jumlah'] ?? $v['count'] ?? 1;
                        if ($pName !== '') {
                            $normalized[] = ['product_name' => str_replace('_', ' ', (string) $pName), 'qty' => max(1, (int) $pQty)];
                        }
                    } elseif (is_string($k) && is_numeric($v)) {
                        $normalized[] = ['product_name' => str_replace('_', ' ', $k), 'qty' => max(1, (int) $v)];
                    }
                }
                if (!empty($normalized)) {
                    return $normalized;
                }
            }

            if (preg_match_all('/["\']?(?:product_name|name|menu)["\']?\s*:\s*["\']([^"\']+)["\']\s*,\s*["\']?(?:qty|quantity|jumlah)["\']?\s*:\s*(\d+)/i', $trimmed, $jsonMatches, PREG_SET_ORDER)) {
                $extracted = [];
                foreach ($jsonMatches as $jm) {
                    $extracted[] = ['product_name' => str_replace('_', ' ', trim($jm[1])), 'qty' => max(1, (int) $jm[2])];
                }
                if (!empty($extracted)) {
                    return $extracted;
                }
            }

            $parsedTextItems = [];
            $cleanedText = trim($trimmed, "[]{} ");
            $parts = preg_split('/[,;\n]+/', $cleanedText);

            foreach ($parts as $part) {
                $part = str_replace('_', ' ', trim($part, " \t\n\r\0\x0B\"'{}[]"));
                if ($part === '') {
                    continue;
                }
                $part = preg_replace('/^\d+\.\s*/', '', $part);

                if (preg_match('/^(?:pesan\s+)?(.+?)\s*\(\s*x?\s*(\d+)\s*(?:pcs|porsi|bungkus|item)?\s*\)$/i', $part, $m)) {
                    $parsedTextItems[] = ['product_name' => trim($m[1], " \"':-"), 'qty' => max(1, (int) $m[2])];
                } elseif (preg_match('/^(?:pesan\s+)?(.+?)\s*(?:[:=]|\s+x)\s*(\d+)\s*(?:pcs|porsi|bungkus|item)?$/i', $part, $m)) {
                    $parsedTextItems[] = ['product_name' => trim($m[1], " \"':-"), 'qty' => max(1, (int) $m[2])];
                } elseif (preg_match('/^(?:pesan\s+)?(.+?)\s+(\d+)\s*(?:pcs|porsi|bungkus|item)?$/i', $part, $m)) {
                    $parsedTextItems[] = ['product_name' => trim($m[1], " \"':-"), 'qty' => max(1, (int) $m[2])];
                } elseif (preg_match('/^(\d+)\s*(?:x|pcs|porsi|bungkus|item)?\s+(.+)$/i', $part, $m)) {
                    $parsedTextItems[] = ['product_name' => trim($m[2], " \"':-"), 'qty' => max(1, (int) $m[1])];
                } else {
                    $parsedTextItems[] = ['product_name' => $part, 'qty' => 1];
                }
            }

            if (!empty($parsedTextItems)) {
                return $parsedTextItems;
            }
        }

        return [];
    }

    private function sendFonnteMedia(string $phone, string $message, ?string $mediaUrl = null): array
    {
        $token = trim((string) env('FONNTE_TOKEN', ''));
        $payload = [
            'target'  => $phone,
            'message' => $mediaUrl ? ($message . "\n\nTautan QRIS: " . $mediaUrl) : $message,
        ];

        if ($mediaUrl) {
            $payload['url'] = $mediaUrl;
        }

        try {
            $res = Http::withoutVerifying()
                ->withHeaders(['Authorization' => $token])
                ->post('https://api.fonnte.com/send', $payload);
            return $res->json() ?? ['raw' => $res->body()];
        } catch (\Exception $e) {
            Log::error('Fonnte Error: ' . $e->getMessage());
            return ['status' => false, 'error' => $e->getMessage()];
        }
    }

    private function toLocalPhone(string $waNumber): string
    {
        $clean = preg_replace('/[^0-9]/', '', $waNumber);
        if (str_starts_with($clean, '62')) {
            return '0' . substr($clean, 2);
        }
        if (str_starts_with($clean, '8')) {
            return '0' . $clean;
        }
        return $clean;
    }

    private function getPhoneVariants(string $localPhone): array
    {
        $variants = [$localPhone];
        if (str_starts_with($localPhone, '0')) {
            $variants[] = '62' . substr($localPhone, 1);
            $variants[] = '+62' . substr($localPhone, 1);
        }
        return $variants;
    }
}