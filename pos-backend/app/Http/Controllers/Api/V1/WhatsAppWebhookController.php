<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\Store;
use App\Models\CashierSession;
use App\Models\Order;
use App\Models\Product;
use App\Models\User;
use App\Services\WhastApp\LlmWhatsAppService;
use App\Services\Payment\PaymentServiceInterface;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class WhatsAppWebhookController extends Controller
{
    protected LlmWhatsAppService $llmService;
    protected PaymentServiceInterface $paymentService;

    public function __construct(LlmWhatsAppService $llmService, PaymentServiceInterface $paymentService)
    {
        $this->llmService = $llmService;
        $this->paymentService = $paymentService;
    }

    /**
     * Endpoint opsional untuk memicu sapaan awal ("Ada yang bisa saya bantu?")
     * sebelum Pelanggan atau Owner mengetik pesan (misal saat klik tombol WA di Flutter / Postman).
     */
    public function triggerInitialGreeting(Request $request)
    {
        $sender = $request->input('sender') ?? $request->input('from') ?? $request->input('target_phone');
        $device = $request->input('device') ?? $request->input('to') ?? $request->input('bot_phone');

        if (empty($sender) || empty($device)) {
            return response()->json([
                'status'  => 'error',
                'message' => 'Parameter sender (target_phone) dan device (bot_phone) wajib diisi.',
            ], 422);
        }

        $simulatedRequest = new Request([
            'sender'  => $sender,
            'device'  => $device,
            'message' => '', // Pesan kosong akan otomatis memicu Welcome Banner
        ]);

        return $this->handleWebhook($simulatedRequest);
    }

    /**
     * Handler utama Webhook WhatsApp (Fonnte / Postman)
     */
    public function handleWebhook(Request $request)
    {
        Log::info('Incoming WhatsApp Webhook:', $request->all());

        $senderRaw = $request->input('sender') ?? $request->input('from');
        $message   = trim($request->input('message') ?? $request->input('body') ?? '');
        $deviceBot = $request->input('device') ?? $request->input('to');

        if (empty($senderRaw)) {
            return response()->json(['status' => 'ignored', 'reason' => 'empty sender payload'], 400);
        }

        $senderPhone = $this->toLocalPhone($senderRaw);
        $botPhone    = $this->toLocalPhone($deviceBot ?? '');

        // Abaikan jika pesan berasal dari nomor bot itu sendiri (loop prevention)
        if (!empty($botPhone) && $senderPhone === $botPhone) {
            return response()->json(['status' => 'ignored', 'reason' => 'self message']);
        }

        // 1. Validasi Nomor di Database (Kasir Cabang / Toko Pusat / Pengirim)
        $cashierUser = null;
        $store = null;

        if (!empty($botPhone)) {
            $cashierUser = User::role('cashier')->where('phone', $botPhone)->first()
                ?? User::where('phone', $botPhone)->first();

            if ($cashierUser && !$cashierUser->hasRole('owner')) {
                $store = Store::find($cashierUser->store_id);
            } else {
                $cashierUser = null;
                $store = Store::where('phone', $botPhone)->first();
            }
        }

        // Fallback jika pengujian di Postman tidak menyertakan nomor device/to tapi pengirim adalah Owner/User terdaftar
        $senderUser = User::where('phone', $senderPhone)->first();
        if (!$store && $senderUser) {
            $store = Store::find($senderUser->store_id);
        }

        // Jika nomor tetap tidak ditemukan di database
        if (!$store) {
            return response()->json([
                'status'        => 'error',
                'message'       => 'Nomor tidak teregistrasi',
                'reason'        => 'unregistered phone number in database',
                'phone_checked' => $botPhone ?: $senderPhone,
            ], 404);
        }

        // Opsional: jika di Postman menguji nomor pengirim yang wajib teregistrasi (require_registered_user=true)
        if ($request->boolean('require_registered_user') && !$senderUser) {
            return response()->json([
                'status'       => 'error',
                'message'      => 'Nomor tidak teregistrasi',
                'sender_phone' => $senderPhone,
            ], 404);
        }

        // 2. Cek apakah pengirim adalah Owner terdaftar untuk toko ini
        if ($senderUser && $senderUser->hasRole('owner') && (int) $senderUser->store_id === (int) $store->id) {
            return $this->handleOwnerChat($senderUser, $store, $message, $senderPhone);
        }

        // 3. Jika bukan Owner, tetapi mengirim pesan ke Nomor WA Utama Toko (bukan nomor cabang/kasir)
        if (!$cashierUser && !empty($botPhone) && $this->toLocalPhone($store->phone ?? '') === $botPhone) {
            $unauthText = "Halo Kak! 👋 Mohon maaf, nomor WhatsApp ini khusus untuk layanan manajemen internal Owner *{$store->name}*.\n\nUntuk melihat menu, mengecek promo, atau melakukan pemesanan, silakan hubungi nomor WhatsApp Cabang kami ya Kak. Terima kasih! 🙏";
            $waRes = $this->sendWhatsAppMessage($senderPhone, $unauthText);

            return response()->json([
                'status'          => 'unauthorized_store_access',
                'message'         => 'Akses khusus Owner',
                'fonnte_response' => $waRes,
            ], 403);
        }

        // 4. Jika bukan Owner, perlakukan sebagai Pelanggan di Nomor WA Cabang
        return $this->handleCustomerChat($store, $message, $senderPhone, $cashierUser);
    }

    /**
     * Menangani percakapan khusus Owner:
     * - Sambutan awal ("Ada yang bisa saya bantu?")
     * - Laporan Penjualan (Harian, 7 Hari, Custom, Filter Kasir)
     * - Download Laporan ke PDF atau Excel
     * - Cek Stok Menipis & Tambah Stok Produk Global (Semua Cabang)
     * - Obrolan di luar topik tetapi tetap nyambung dengan riwayat chat
     */
    protected function handleOwnerChat(User $owner, Store $store, string $message, string $ownerPhone)
    {
        $sessionKey      = "owner_{$store->id}_{$ownerPhone}";
        $ownerGreetKey   = "wa_owner_greeted_{$store->id}_{$ownerPhone}";
        $isFirstOwnerMsg = !Cache::has($ownerGreetKey);
        $chatHistory     = $this->getChatHistory($sessionKey);

        // Tandai bahwa Owner sudah disapa pada sesi ini (berlaku 6 jam)
        Cache::put($ownerGreetKey, true, now()->addHours(6));

        $ownerWelcomeBanner = "Halo Owner *{$owner->name}*! 👋 Selamat datang di Layanan Manajemen *{$store->name}*.\n"
            . "*Ada yang bisa saya bantu hari ini?*\n\n"
            . "Berikut layanan yang dapat Anda gunakan:\n"
            . "• 📊 *Laporan Penjualan* (Harian, 7 Hari Terakhir, Custom Tanggal, & Filter Kasir)\n"
            . "• 📥 *Unduh Laporan* ke dalam format **PDF** atau **Excel**\n"
            . "• 📦 *Manajemen Stok Global* (Cek stok menipis & tambah stok untuk semua cabang)\n"
            . "------------------------\n\n";

        // Jika trigger awal tanpa teks pesan atau sapaan pembuka singkat ("halo", "p", "hai", "menu")
        if (empty($message) || preg_match('/^(halo|hai|hi|p|pagi|siang|sore|malam|assalamualaikum|permisi|menu|bantuan|help|mulai|start)$/i', trim($message))) {
            $welcomeReply = rtrim($ownerWelcomeBanner) . "\n\n💡 _Silakan ketik perintah seperti: *\"Laporan hari ini\"*, *\"Cek stok menipis\"*, atau *\"Tambah stok [Nama Produk] 50\"*._";
            $this->appendChatHistory($sessionKey, $message ?: 'halo', $welcomeReply);
            $waRes = $this->sendWhatsAppMessage($ownerPhone, $welcomeReply);

            return response()->json([
                'status'          => 'owner_welcome_greeting_sent',
                'fonnte_response' => $waRes,
            ]);
        }

        $prefixOwnerGreeting = $isFirstOwnerMsg ? $ownerWelcomeBanner : '';

        // Panggil LLM Service (kompatibel baik dengan 3 argumen maupun 4 argumen + $chatHistory)
        $result     = $this->llmService->processOwnerReport($owner, $store, $message, $chatHistory);
        $intentData = $result['parsed_intent'] ?? [];
        $intent     = $intentData['intent'] ?? 'report_query';

        // Deteksi fallback lokal tambahan jika LlmWhatsAppService belum mengenali intent stok / sapaan
        $lowerMsg = strtolower($message);
        if ($intent === 'report_query') {
            if (preg_match('/\b(tambah|restock|isi ulang|update)\s+stok\b/i', $lowerMsg)) {
                $intent = 'restock_product';
            } elseif (preg_match('/\b(stok\s+menipis|stok\s+habis|cek\s+stok|sisa\s+stok)\b/i', $lowerMsg)) {
                $intent = 'check_low_stock';
            }
        }

        // =========================================================================
        // CASE 1: OWNER MENGECEK STOK PRODUK YANG MENIPIS (GLOBAL)
        // =========================================================================
        if ($intent === 'check_low_stock') {
            $lowStocks = Product::where('store_id', $store->id)
                ->with('stock')
                ->get()
                ->filter(fn($p) => ($p->stock?->quantity ?? 0) <= 10);

            if ($lowStocks->isEmpty()) {
                $replyText = $prefixOwnerGreeting
                    . "✅ Laporan Stok Global *{$store->name}*:\nSaat ini seluruh produk di semua cabang masih memiliki stok aman (di atas 10 pcs).";
            } else {
                $replyText = $prefixOwnerGreeting
                    . "⚠️ *DAFTAR STOK PRODUK MENIPIS (GLOBAL)*\n"
                    . "Toko: *{$store->name}* _(Berlaku Semua Cabang)_\n"
                    . "------------------------\n";

                foreach ($lowStocks as $p) {
                    $qty = (int) ($p->stock?->quantity ?? 0);
                    $replyText .= "• *{$p->name}* : Sisa *{$qty} pcs*\n";
                }

                $sampleName = $lowStocks->first()->name ?? 'Produk';
                $replyText .= "------------------------\n"
                    . "💡 _Untuk menambah stok global, silakan balas dengan format: *\"Tambah stok {$sampleName} 50\"*_";
            }

            $this->appendChatHistory($sessionKey, $message, $replyText);
            $waRes = $this->sendWhatsAppMessage($ownerPhone, $replyText);

            return response()->json([
                'status'          => 'owner_low_stock_checked',
                'llm_result'      => $result,
                'fonnte_response' => $waRes,
            ]);
        }

        // =========================================================================
        // CASE 2: OWNER MENAMBAH STOK PRODUK GLOBAL (UNTUK SEMUA CABANG)
        // =========================================================================
        if ($intent === 'restock_product') {
            $restockItems = $intentData['restock_items'] ?? [];

            // Jika LLM belum mengekstrak restock_items, ekstrak otomatis lewat pencocokan nama produk di database
            if (empty($restockItems)) {
                $allProducts = Product::where('store_id', $store->id)->get();
                foreach ($allProducts as $prod) {
                    $pName = strtolower($prod->name);
                    if (str_contains($lowerMsg, $pName)) {
                        $escaped = preg_quote($pName, '/');
                        $qtyFound = 0;
                        if (preg_match('/' . $escaped . '\s*(?:sebanyak|sejumlah|плюс|\+)?\s*(\d+)/i', $lowerMsg, $m)) {
                            $qtyFound = (int) $m[1];
                        } elseif (preg_match('/(\d+)\s*(?:pcs|porsi|bungkus|item|stok)?\s*(?:untuk|ke)?\s*' . $escaped . '/i', $lowerMsg, $m)) {
                            $qtyFound = (int) $m[1];
                        }
                        if ($qtyFound > 0) {
                            $restockItems[] = [
                                'product_id' => $prod->id,
                                'qty_to_add' => $qtyFound,
                            ];
                        }
                    }
                }
            }

            $updatedLines = [];
            if (!empty($restockItems)) {
                DB::transaction(function () use ($store, $restockItems, &$updatedLines) {
                    foreach ($restockItems as $item) {
                        $product = Product::where('store_id', $store->id)
                            ->with('stock')
                            ->find($item['product_id'] ?? 0);

                        $qtyToAdd = (int) ($item['qty_to_add'] ?? 0);

                        if ($product && $qtyToAdd > 0) {
                            if ($product->stock) {
                                $oldStock = (int) $product->stock->quantity;
                                $product->stock->increment('quantity', $qtyToAdd);
                                $newStock = $oldStock + $qtyToAdd;
                            } else {
                                $oldStock = 0;
                                $newStock = $qtyToAdd;
                                $product->stock()->create([
                                    'store_id' => $store->id,
                                    'quantity' => $qtyToAdd,
                                ]);
                            }

                            $updatedLines[] = "• *{$product->name}*: {$oldStock} pcs ➡️ *{$newStock} pcs* (+{$qtyToAdd})";
                        }
                    }
                });
            }

            if (!empty($updatedLines)) {
                $replyText = $prefixOwnerGreeting
                    . "✅ * PENAMBAHAN STOK GLOBAL BERHASIL*\n"
                    . "Stok berikut telah diperbarui dan berlaku untuk seluruh cabang *{$store->name}*:\n"
                    . "------------------------\n"
                    . implode("\n", $updatedLines) . "\n"
                    . "------------------------\n"
                    . "Apakah ada stok produk lain yang ingin ditambahkan, atau ingin mengecek laporan penjualan?";
            } else {
                $replyText = $prefixOwnerGreeting
                    . ($intentData['reply_summary'] ?? "Mohon maaf Owner, nama produk atau jumlah stok yang ingin ditambahkan belum terdeteksi. Silakan gunakan format seperti: *\"Tambah stok Kopi Susu 50\"*.");
            }

            $this->appendChatHistory($sessionKey, $message, $replyText);
            $waRes = $this->sendWhatsAppMessage($ownerPhone, $replyText);

            return response()->json([
                'status'          => 'owner_restock_processed',
                'updated_items'   => $updatedLines,
                'llm_result'      => $result,
                'fonnte_response' => $waRes,
            ]);
        }

        // =========================================================================
        // CASE 3: OBROLAN UMUM / DI LUAR TOPIK OWNER (TETAP NYAMBUNG)
        // =========================================================================
        if ($intent !== 'report_query') {
            $replyText = $prefixOwnerGreeting
                . ($intentData['reply_summary'] ?? "Halo Owner *{$owner->name}*! Anda dapat meminta **Laporan Penjualan** (Harian, 7 Hari Terakhir, Custom Tanggal, atau Filter Kasir), mengunduhnya ke **PDF/Excel**, atau **Menambah Stok Produk Global**.");

            $this->appendChatHistory($sessionKey, $message, $replyText);
            $waRes = $this->sendWhatsAppMessage($ownerPhone, $replyText);

            return response()->json([
                'status'          => 'owner_general_chat',
                'llm_result'      => $result,
                'fonnte_response' => $waRes,
            ]);
        }

        // =========================================================================
        // CASE 4: LAPORAN PENJUALAN & DOWNLOAD PDF / EXCEL
        // =========================================================================
        $lastReportCacheKey = "wa_owner_last_report_{$store->id}_{$ownerPhone}";
        $lastReportParams   = Cache::get($lastReportCacheKey, []);

        // Deteksi format export (PDF / Excel) dari LLM maupun dari kata kunci pesan Owner
        $exportFormat = strtolower($intentData['export_format'] ?? 'none');
        if ($exportFormat === 'none') {
            if (!empty($intentData['export_pdf']) || preg_match('/\b(pdf|cetak pdf|download pdf)\b/i', $lowerMsg)) {
                $exportFormat = 'pdf';
            } elseif (preg_match('/\b(excel|xls|xlsx|csv|spreadsheet)\b/i', $lowerMsg)) {
                $exportFormat = 'excel';
            }
        }

        // Jika Owner menindaklanjuti chat sebelumnya ("Download PDF" / "Excel-nya ya"), gunakan filter laporan terakhir
        $isFollowUpExport = in_array($exportFormat, ['pdf', 'excel'])
            && empty($intentData['start_date'])
            && ($intentData['range'] ?? 'today') === 'today'
            && !preg_match('/\b(hari ini|today|7 hari|seminggu)\b/i', $lowerMsg)
            && !empty($lastReportParams);

        $range     = $isFollowUpExport ? ($lastReportParams['range'] ?? 'today') : ($intentData['range'] ?? 'today');
        $cashierId = $isFollowUpExport ? ($lastReportParams['cashier_id'] ?? null) : ($intentData['cashier_id'] ?? null);
        $rawStart  = $isFollowUpExport ? ($lastReportParams['start_date'] ?? null) : ($intentData['start_date'] ?? null);
        $rawEnd    = $isFollowUpExport ? ($lastReportParams['end_date'] ?? null) : ($intentData['end_date'] ?? null);

        // Simpan parameter laporan saat ini ke Cache (berlaku 2 jam) agar nyambung jika setelah ini Owner minta export
        Cache::put($lastReportCacheKey, [
            'range'      => $range,
            'start_date' => $rawStart,
            'end_date'   => $rawEnd,
            'cashier_id' => $cashierId,
        ], now()->addHours(2));

        $startDate   = Carbon::today()->startOfDay();
        $endDate     = Carbon::today()->endOfDay();
        $periodLabel = 'Hari Ini (' . Carbon::today()->format('d M Y') . ')';

        if ($range === '7_days') {
            $startDate   = Carbon::today()->subDays(6)->startOfDay();
            $endDate     = Carbon::today()->endOfDay();
            $periodLabel = '7 Hari Terakhir (' . $startDate->format('d M Y') . ' - ' . $endDate->format('d M Y') . ')';
        } elseif ($range === 'custom' && !empty($rawStart)) {
            $startDate   = Carbon::parse($rawStart)->startOfDay();
            $endDate     = !empty($rawEnd)
                ? Carbon::parse($rawEnd)->endOfDay()
                : $startDate->copy()->endOfDay();
            $periodLabel = 'Custom (' . $startDate->format('d M Y') . ' s/d ' . $endDate->format('d M Y') . ')';
        }

        $cashierLabel = 'Semua Kasir';
        $ordersQuery  = Order::where('store_id', $store->id)
            ->with(['items'])
            ->whereIn('status', ['paid', 'completed', 'settlement', 'success'])
            ->whereBetween('created_at', [$startDate, $endDate]);

        if (!empty($cashierId)) {
            $ordersQuery->where('cashier_id', $cashierId);
            $cashierObj = User::find($cashierId);
            if ($cashierObj) {
                $cashierLabel = $cashierObj->name;
            }
        }

        $orders            = $ordersQuery->orderBy('created_at', 'desc')->get();
        $totalTransactions = $orders->count();
        $totalRevenue      = $orders->sum('total');
        $qrisTotal         = $orders->where('payment_method', 'qris')->sum('total');
        $cashTotal         = $orders->where('payment_method', 'cash')->sum('total');

        $summaryIntro = $intentData['reply_summary'] ?? "Berikut laporan penjualan toko *{$store->name}*:";

        $reportText = $prefixOwnerGreeting
            . "📊 *LAPORAN PENJUALAN OWNER*\n"
            . "{$summaryIntro}\n\n"
            . "🏪 *Toko:* {$store->name}\n"
            . "📅 *Periode:* {$periodLabel}\n"
            . "👤 *Filter Kasir:* {$cashierLabel}\n"
            . "------------------------\n"
            . "🧾 *Total Transaksi:* {$totalTransactions} pesanan\n"
            . "💳 *Total QRIS:* Rp " . number_format($qrisTotal, 0, ',', '.') . "\n"
            . "💵 *Total Cash (POS):* Rp " . number_format($cashTotal, 0, ',', '.') . "\n"
            . "💰 *Total Omzet:* *Rp " . number_format($totalRevenue, 0, ',', '.') . "*\n"
            . "------------------------";

        $documentUrl = null;

        if (in_array($exportFormat, ['pdf', 'excel'])) {
            $documentUrl = $this->generateOwnerReportFile(
                $store,
                $orders,
                $exportFormat,
                $periodLabel,
                $cashierLabel,
                $totalTransactions,
                $qrisTotal,
                $cashTotal,
                $totalRevenue
            );

            $formatLabel = strtoupper($exportFormat);
            $reportText .= "\n\n📎 File laporan dalam format *{$formatLabel}* telah disiapkan pada tautan/lampiran berikut.";
        } else {
            $reportText .= "\n\n📥 _Apakah Anda ingin mengunduh laporan ini? Balas *\"Download PDF\"* atau *\"Download Excel\"*._";
        }

        $this->appendChatHistory($sessionKey, $message, $reportText);
        $waRes = $this->sendWhatsAppMessage($ownerPhone, $reportText, $documentUrl);

        return response()->json([
            'status'         => 'owner_report_sent',
            'export_format'  => $exportFormat,
            'document_url'   => $documentUrl,
            'report_summary' => [
                'period'             => $periodLabel,
                'cashier_filter'     => $cashierLabel,
                'total_transactions' => $totalTransactions,
                'total_revenue'      => $totalRevenue,
            ],
            'llm_result'      => $result,
            'fonnte_response' => $waRes,
        ]);
    }

    /**
     * Menangani alur percakapan dan pemesanan Pelanggan di Nomor WA Cabang
     */
    protected function handleCustomerChat(Store $store, string $message, string $customerPhone, ?User $cashierUser)
    {
        // 1. Cek apakah kasir cabang sedang buka sesi
        $activeSessionQuery = CashierSession::where('store_id', $store->id)
            ->where('status', 'open');

        if ($cashierUser) {
            $activeSessionQuery->where('user_id', $cashierUser->id);
        }

        $activeSession = $activeSessionQuery->latest()->first();

        if (!$activeSession) {
            $branchLabel = $cashierUser?->branch_name ?? $cashierUser?->name ?? 'Cabang Utama';
            $closedText = "Halo Kak! 👋 Selamat datang di layanan WhatsApp *{$store->name} ({$branchLabel})*.\n\nMohon maaf, saat ini toko kami sedang tutup (sesi kasir belum dibuka). Silakan hubungi kami kembali pada jam operasional ya Kak. Terima kasih! 🙏";
            $waRes = $this->sendWhatsAppMessage($customerPhone, $closedText);

            return response()->json([
                'status'          => 'session_closed',
                'message'         => 'Maaf sedang tutup',
                'reason'          => 'cashier has no active session',
                'fonnte_response' => $waRes,
            ]);
        }

        $branchName  = $cashierUser?->branch_name ?? 'Cabang Utama';
        $greetingKey = "wa_greeted_{$store->id}_{$activeSession->id}_{$customerPhone}";
        $cartKey     = "wa_cart_{$store->id}_{$activeSession->id}_{$customerPhone}";
        $sessionKey  = "cust_{$store->id}_{$activeSession->id}_{$customerPhone}";

        $isFirstChat = !Cache::has($greetingKey);
        $currentCart = Cache::get($cartKey, []);
        $chatHistory = $this->getChatHistory($sessionKey);

        $csWelcomeBanner = "Halo Kak! 👋 Selamat datang di layanan pemesanan *{$store->name} ({$branchName})*.\n"
            . "Saya asisten virtual toko, *ada yang bisa saya bantu untuk pesanan Kakak hari ini?*\n"
            . "💡 _Kakak dapat melihat daftar menu, menanyakan promo yang berlaku, atau langsung menyebutkan produk yang ingin dipesan._\n\n";

        // Tandai bahwa pelanggan sudah disapa pada sesi ini (berlaku 6 jam)
        Cache::put($greetingKey, true, now()->addHours(6));

        // Jika trigger awal tanpa teks pesan, langsung kirim sambutan CS + daftar menu
        if (empty($message)) {
            $orderData = $this->llmService->processCustomerOrder($store, 'halo', $currentCart, $chatHistory);
            $welcomeReply = $csWelcomeBanner . ($orderData['formatted_menu'] ?? '');
            $this->appendChatHistory($sessionKey, 'halo', $welcomeReply);
            $waRes = $this->sendWhatsAppMessage($customerPhone, $welcomeReply);

            return response()->json([
                'status'          => 'welcome_greeting_sent',
                'fonnte_response' => $waRes,
            ]);
        }

        // 2. Proses pesan pelanggan via LLM dengan menyertakan currentCart DAN chatHistory
        $orderData = $this->llmService->processCustomerOrder($store, $message, $currentCart, $chatHistory);
        $intent    = $orderData['intent'] ?? 'out_of_topic';
        $items     = $orderData['items'] ?? [];

        $prefixGreeting = $isFirstChat ? $csWelcomeBanner : '';

        // CASE A: Pelanggan bertanya apakah bisa bayar Cash / Tunai
        if ($intent === 'ask_cash_payment') {
            $reply = $prefixGreeting . ($orderData['message'] ?? "Mohon maaf Kak, untuk pemesanan melalui WhatsApp hanya bisa menggunakan metode pembayaran *QRIS Dinamis* (belum melayani pembayaran Cash/Tunai).");
            if (!empty($currentCart)) {
                $reply .= "\n\n" . $this->buildDraftReceiptText($currentCart)
                    . "\nApakah ada produk yang ingin ditambahkan lagi, atau ketik *Lanjut Bayar* untuk menampilkan kode QRIS?";
            } else {
                $reply .= "\n\nApakah ada menu yang ingin Kakak pesan hari ini?";
            }

            $this->appendChatHistory($sessionKey, $message, $reply);
            $waRes = $this->sendWhatsAppMessage($customerPhone, $reply);

            return response()->json([
                'status'          => 'cash_payment_rejected',
                'llm_result'      => $orderData,
                'fonnte_response' => $waRes,
            ]);
        }

        // CASE B: Pelanggan membatalkan keranjang
        if ($intent === 'cancel_order') {
            Cache::forget($cartKey);
            $reply = $prefixGreeting . ($orderData['message'] ?? "Baik Kak, pesanan di keranjang Anda telah dibatalkan. Jika ingin memesan kembali, silakan beri tahu saya ya!");
            $this->appendChatHistory($sessionKey, $message, $reply);
            $waRes = $this->sendWhatsAppMessage($customerPhone, $reply);

            return response()->json([
                'status'          => 'order_cancelled',
                'llm_result'      => $orderData,
                'fonnte_response' => $waRes,
            ]);
        }

        // CASE C: Pelanggan menambah / memesan produk -> Masukkan ke keranjang sementara
        if ($intent === 'add_to_cart' && !empty($items)) {
            $addedAny = false;
            $insufficientStockMsg = [];

            foreach ($items as $cartItem) {
                $product = Product::where('store_id', $store->id)
                    ->where('is_active', true)
                    ->with('stock')
                    ->find($cartItem['product_id'] ?? 0);

                if (!$product) {
                    continue;
                }

                $availableStock   = (int) ($product->stock?->quantity ?? 0);
                $qty              = max(1, (int) ($cartItem['qty'] ?? 1));
                $pid              = $product->id;
                $currentQtyInCart = $currentCart[$pid]['quantity'] ?? 0;

                if ($availableStock < ($currentQtyInCart + $qty)) {
                    $insufficientStockMsg[] = "Stok *{$product->name}* saat ini tersisa {$availableStock} pcs.";
                    continue;
                }

                if (isset($currentCart[$pid])) {
                    $currentCart[$pid]['quantity'] += $qty;
                    $currentCart[$pid]['subtotal'] = $currentCart[$pid]['quantity'] * $product->price;
                } else {
                    $currentCart[$pid] = [
                        'product_id'   => $product->id,
                        'product_name' => $product->name,
                        'price'        => (int) $product->price,
                        'quantity'     => $qty,
                        'subtotal'     => (int) $product->price * $qty,
                    ];
                }
                $addedAny = true;
            }

            if (!$addedAny) {
                $stockNote = !empty($insufficientStockMsg) ? implode(' ', $insufficientStockMsg) . "\n\n" : '';
                $reply = $prefixGreeting . "Mohon maaf Kak, produk yang dipilih sedang tidak mencukupi atau tidak tersedia.\n"
                    . $stockNote
                    . ($orderData['formatted_menu'] ?? '');

                $this->appendChatHistory($sessionKey, $message, $reply);
                $waRes = $this->sendWhatsAppMessage($customerPhone, $reply);

                return response()->json([
                    'status'          => 'product_not_found',
                    'llm_result'      => $orderData,
                    'fonnte_response' => $waRes,
                ]);
            }

            Cache::put($cartKey, $currentCart, now()->addHours(2));

            $draftReceipt = $this->buildDraftReceiptText($currentCart);
            $stockWarning = !empty($insufficientStockMsg) ? "⚠️ _Catatan: " . implode(' ', $insufficientStockMsg) . "_\n\n" : '';

            $replyText = $prefixGreeting
                . "Baik Kak, pesanan sudah dicatat! ✅\n\n"
                . $stockWarning
                . $draftReceipt . "\n"
                . "❓ *Apakah ada produk yang ingin ditambahkan lagi?*\n"
                . "• Ketik *nama & jumlah produk* jika ingin menambah pesanan.\n"
                . "• Balas *Cukup* atau *Lanjut Bayar* untuk menerbitkan pembayaran **QRIS Dinamis** _(Mohon maaf, pembayaran hanya bisa menggunakan QRIS)_.";

            $this->appendChatHistory($sessionKey, $message, $replyText);
            $waRes = $this->sendWhatsAppMessage($customerPhone, $replyText);

            return response()->json([
                'status'          => 'cart_updated_waiting_confirmation',
                'current_cart'    => array_values($currentCart),
                'llm_result'      => $orderData,
                'fonnte_response' => $waRes,
            ]);
        }

        // CASE D: Pelanggan konfirmasi selesai memilih ("Cukup" / "Lanjut Bayar") -> Terbitkan Struk Order & QRIS Dinamis
        if ($intent === 'confirm_checkout') {
            if (empty($currentCart)) {
                $reply = $prefixGreeting . "Keranjang pesanan Kakak masih kosong. Silakan pilih produk dari daftar menu berikut terlebih dahulu ya:\n\n" . ($orderData['formatted_menu'] ?? '');
                $this->appendChatHistory($sessionKey, $message, $reply);
                $waRes = $this->sendWhatsAppMessage($customerPhone, $reply);

                return response()->json([
                    'status'          => 'empty_cart_checkout_attempt',
                    'llm_result'      => $orderData,
                    'fonnte_response' => $waRes,
                ]);
            }

            return $this->finalizeOrderAndSendQris($store, $activeSession, $currentCart, $customerPhone, $cartKey, $sessionKey, $message, $orderData);
        }

        // CASE E: Greeting, Tanya Menu, Tanya Promo, atau Chat di Luar Topik (Tetap Nyambung)
        $replyMessage = $prefixGreeting . ($orderData['message'] ?? ($orderData['formatted_menu'] ?? 'Silakan sebutkan pesanan yang ingin dibeli.'));

        // Pastikan jika tanya menu / greeting tetapi LLM belum menyertakan daftar harga, lampirkan menu terformat
        if (in_array($intent, ['greeting', 'ask_menu']) && !str_contains($replyMessage, 'Rp')) {
            $replyMessage .= "\n\n" . ($orderData['formatted_menu'] ?? '');
        }

        // Jembatan percakapan (Bridge): Jika pelanggan bertanya di luar topik/promo saat keranjang sudah terisi,
        // sambungkan kembali ke status keranjang agar percakapan tidak terputus
        if ($intent === 'out_of_topic' && !empty($currentCart)) {
            $totalItems = collect($currentCart)->sum('quantity');
            $replyMessage .= "\n\n🛒 _Info Keranjang: Saat ini Kakak memiliki *{$totalItems} item* di daftar pesanan. Silakan ketik *Lanjut Bayar* untuk pembayaran QRIS, atau sebutkan menu lain jika ingin menambah pesanan ya!_";
        }

        $this->appendChatHistory($sessionKey, $message, $replyMessage);
        $waRes = $this->sendWhatsAppMessage($customerPhone, $replyMessage);

        return response()->json([
            'status'          => 'customer_' . $intent,
            'llm_result'      => $orderData,
            'fonnte_response' => $waRes,
        ]);
    }

    /**
     * Membuat Order ke Database, menampilkan Struk Order, dan mengirimkan QRIS Dinamis
     */
    protected function finalizeOrderAndSendQris(
        Store $store,
        CashierSession $activeSession,
        array $currentCart,
        string $customerPhone,
        string $cartKey,
        string $sessionKey,
        string $userMessage,
        array $orderData
    ) {
        try {
            $order = DB::transaction(function () use ($store, $activeSession, $currentCart, $customerPhone) {
                $subtotal = collect($currentCart)->sum('subtotal');

                $newOrder = Order::create([
                    'store_id'           => $store->id,
                    'cashier_session_id' => $activeSession->id,
                    'cashier_id'         => $activeSession->user_id,
                    'order_number'       => 'WA-' . strtoupper(Str::random(6)),
                    'subtotal'           => $subtotal,
                    'discount'           => 0,
                    'tax'                => 0,
                    'total'              => $subtotal,
                    'payment_method'     => 'qris',
                    'status'             => 'pending',
                    'customer_phone'     => $customerPhone,
                    'order_source'       => 'whatsapp',
                ]);

                foreach ($currentCart as $item) {
                    $newOrder->items()->create($item);
                }

                return $newOrder->load('items');
            });

            // Bersihkan keranjang sementara setelah Order resmi dibuat
            Cache::forget($cartKey);

            $payment = $this->paymentService->createQrisPayment($order);
            $qrisImageUrl = $payment->qr_url;

            $totalQty = $order->items->sum('quantity');
            $itemLines = "";
            foreach ($order->items as $oi) {
                $itemLines .= "• {$oi->product_name} (x{$oi->quantity}) : Rp " . number_format($oi->subtotal, 0, ',', '.') . "\n";
            }

            $replyText = "🧾 *STRUK ORDER PEMESANAN*\n"
                . "Toko: *{$store->name}*\n"
                . "No. Order: *{$order->order_number}*\n"
                . "Jumlah Item: *{$totalQty} pcs*\n"
                . "------------------------\n"
                . $itemLines
                . "------------------------\n"
                . "*TOTAL BAYAR: Rp " . number_format($order->total, 0, ',', '.') . "*\n"
                . "Metode Pembayaran: *QRIS Dinamis (Non-Tunai)*\n\n"
                . "Silakan scan QRIS terlampir untuk menyelesaikan pembayaran (Berlaku 15 menit). Struk lunas & **Nomor Antrian** akan dikirimkan otomatis setelah pembayaran berhasil. 🙏";

            $this->appendChatHistory($sessionKey, $userMessage, $replyText);
            $waRes = $this->sendWhatsAppMessage($customerPhone, $replyText, $qrisImageUrl);

            return response()->json([
                'status'          => 'order_created_qris_sent',
                'order_id'        => $order->id,
                'order_number'    => $order->order_number,
                'qris_url'        => $qrisImageUrl,
                'llm_result'      => $orderData,
                'fonnte_response' => $waRes,
            ]);
        } catch (\Exception $e) {
            Log::error('WhatsApp Order Error: ' . $e->getMessage());
            $waRes = $this->sendWhatsAppMessage($customerPhone, "Maaf Kak, terjadi kendala saat memproses pembayaran QRIS Anda: " . $e->getMessage());
            return response()->json([
                'status'          => 'error',
                'message'         => $e->getMessage(),
                'llm_result'      => $orderData,
                'fonnte_response' => $waRes,
            ], 500);
        }
    }

    /**
     * Dipanggil setelah pembayaran QRIS berstatus Lunas/Settlement untuk mengirim Struk Lunas & Nomor Antrian
     */
    public function sendPaymentSuccessNotification(Order $order): array
    {
        $order->loadMissing(['items', 'store']);

        if (empty($order->customer_phone)) {
            return ['status' => 'skipped', 'reason' => 'no customer phone'];
        }

        // Hitung Nomor Antrian berdasarkan urutan pesanan yang lunas pada sesi kasir aktif
        $queueCount = Order::where('store_id', $order->store_id)
            ->where('cashier_session_id', $order->cashier_session_id)
            ->whereIn('status', ['paid', 'completed', 'settlement', 'success'])
            ->where('id', '<=', $order->id)
            ->count();

        $queueNumber = 'A-' . str_pad((string) max(1, $queueCount), 3, '0', STR_PAD_LEFT);
        $totalQty    = $order->items->sum('quantity');

        $itemLines = "";
        foreach ($order->items as $oi) {
            $itemLines .= "• {$oi->product_name} (x{$oi->quantity}) : Rp " . number_format($oi->subtotal, 0, ',', '.') . "\n";
        }

        $paidReceiptText = "✅ *PEMBAYARAN BERHASIL (STRUK LUNAS)*\n"
            . "Terima kasih telah berbelanja di *{$order->store?->name}*!\n\n"
            . "🔢 *NOMOR ANTRIAN: {$queueNumber}*\n"
            . "------------------------\n"
            . "No. Struk: *{$order->order_number}*\n"
            . "Waktu Lunas: " . now()->format('d M Y H:i') . "\n"
            . "Status: *LUNAS (QRIS Dinamis)*\n"
            . "Jumlah Order: *{$totalQty} item*\n"
            . "------------------------\n"
            . $itemLines
            . "------------------------\n"
            . "*TOTAL DIBAYAR: Rp " . number_format($order->total, 0, ',', '.') . "*\n\n"
            . "Pesanan Kakak sedang disiapkan oleh kasir kami. Mohon tunjukkan struk dan **Nomor Antrian ({$queueNumber})** ini saat mengambil pesanan ya! 🍟🙏";

        return $this->sendWhatsAppMessage($order->customer_phone, $paidReceiptText);
    }

    /**
     * Membuat file laporan PDF atau Excel (CSV UTF-8 kompatibel Ms. Excel) untuk diunduh Owner via WhatsApp
     */
    private function generateOwnerReportFile(
        Store $store,
        $orders,
        string $format,
        string $periodLabel,
        string $cashierLabel,
        int $totalTransactions,
        int $qrisTotal,
        int $cashTotal,
        int $totalRevenue
    ): ?string {
        try {
            $timestamp = now()->format('Ymd_His');
            $slugStore = Str::slug($store->name);

            if ($format === 'excel') {
                $fileName = "reports/Laporan_{$slugStore}_{$timestamp}.csv";
                $csvContent = "\xEF\xBB\xBF"; // BOM UTF-8 agar langsung rapi saat dibuka di Microsoft Excel
                $csvLines = [
                    ["LAPORAN PENJUALAN - " . strtoupper($store->name)],
                    ["Periode", $periodLabel],
                    ["Filter Kasir", $cashierLabel],
                    ["Total Transaksi", $totalTransactions],
                    ["Total QRIS", $qrisTotal],
                    ["Total Cash", $cashTotal],
                    ["Total Omzet", $totalRevenue],
                    [],
                    ["No", "No. Order", "Tanggal & Waktu", "Metode Bayar", "Status", "Total (Rp)"],
                ];

                foreach ($orders as $index => $ord) {
                    $csvLines[] = [
                        $index + 1,
                        $ord->order_number,
                        Carbon::parse($ord->created_at)->format('Y-m-d H:i:s'),
                        strtoupper($ord->payment_method),
                        strtoupper($ord->status),
                        $ord->total,
                    ];
                }

                $handle = fopen('php://temp', 'r+');
                foreach ($csvLines as $row) {
                    fputcsv($handle, $row);
                }
                rewind($handle);
                $csvContent .= stream_get_contents($handle);
                fclose($handle);

                Storage::disk('public')->put($fileName, $csvContent);
                return url('storage/' . $fileName);
            }

            $rowsHtml = '';
            foreach ($orders as $idx => $ord) {
                $no    = $idx + 1;
                $date  = Carbon::parse($ord->created_at)->format('d M Y H:i');
                $total = number_format($ord->total, 0, ',', '.');
                $rowsHtml .= "<tr>
                    <td style='padding:6px;border:1px solid #ccc;text-align:center;'>{$no}</td>
                    <td style='padding:6px;border:1px solid #ccc;'>{$ord->order_number}</td>
                    <td style='padding:6px;border:1px solid #ccc;'>{$date}</td>
                    <td style='padding:6px;border:1px solid #ccc;text-align:center;'>" . strtoupper($ord->payment_method) . "</td>
                    <td style='padding:6px;border:1px solid #ccc;text-align:right;'>Rp {$total}</td>
                </tr>";
            }

            $html = "<html><head><meta charset='utf-8'><style>body{font-family:sans-serif;font-size:12px;} table{width:100%;border-collapse:collapse;margin-top:15px;}</style></head><body>"
                . "<h2>LAPORAN PENJUALAN - " . strtoupper($store->name) . "</h2>"
                . "<p><strong>Periode:</strong> {$periodLabel}<br>"
                . "<strong>Filter Kasir:</strong> {$cashierLabel}<br>"
                . "<strong>Total Transaksi:</strong> {$totalTransactions} pesanan<br>"
                . "<strong>Total QRIS:</strong> Rp " . number_format($qrisTotal, 0, ',', '.') . "<br>"
                . "<strong>Total Cash:</strong> Rp " . number_format($cashTotal, 0, ',', '.') . "<br>"
                . "<strong>Total Omzet:</strong> Rp " . number_format($totalRevenue, 0, ',', '.') . "</p>"
                . "<table><thead><tr style='background:#f2f2f2;'>"
                . "<th style='padding:6px;border:1px solid #ccc;'>No</th>"
                . "<th style='padding:6px;border:1px solid #ccc;'>No. Order</th>"
                . "<th style='padding:6px;border:1px solid #ccc;'>Waktu</th>"
                . "<th style='padding:6px;border:1px solid #ccc;'>Metode</th>"
                . "<th style='padding:6px;border:1px solid #ccc;'>Total</th>"
                . "</tr></thead><tbody>{$rowsHtml}</tbody></table></body></html>";

            if (class_exists(\Barryvdh\DomPDF\Facade\Pdf::class)) {
                $fileName = "reports/Laporan_{$slugStore}_{$timestamp}.pdf";
                $pdf = \Barryvdh\DomPDF\Facade\Pdf::loadHTML($html);
                Storage::disk('public')->put($fileName, $pdf->output());
                return url('storage/' . $fileName);
            }

            $fileName = "reports/Laporan_{$slugStore}_{$timestamp}.html";
            Storage::disk('public')->put($fileName, $html);
            return url('storage/' . $fileName);
        } catch (\Exception $e) {
            Log::error('Report Generation Error: ' . $e->getMessage());
            return null;
        }
    }

    /**
     * Mengambil riwayat percakapan (Multi-turn Memory) dari Cache
     */
    private function getChatHistory(string $sessionKey): array
    {
        return Cache::get("wa_history_{$sessionKey}", []);
    }

    /**
     * Menyimpan riwayat pesan pengguna & balasan bot ke Cache (Maksimal 20 pesan terakhir, berlaku 2 jam)
     */
    private function appendChatHistory(string $sessionKey, string $userMsg, string $botReply): void
    {
        $key = "wa_history_{$sessionKey}";
        $history = Cache::get($key, []);

        $history[] = ['role' => 'user', 'text' => $userMsg];
        $history[] = ['role' => 'model', 'text' => $botReply];

        if (count($history) > 20) {
            $history = array_slice($history, -20);
        }

        Cache::put($key, $history, now()->addHours(2));
    }

    /**
     * Menyusun teks ringkasan struk sementara saat pelanggan masih memilih produk
     */
    private function buildDraftReceiptText(array $cart): string
    {
        $totalQty   = 0;
        $totalPrice = 0;
        $lines      = "🛒 *RINGKASAN PESANAN SEMENTARA*\n------------------------\n";

        foreach ($cart as $item) {
            $totalQty   += $item['quantity'];
            $totalPrice += $item['subtotal'];
            $lines      .= "• {$item['product_name']} (x{$item['quantity']}) : Rp " . number_format($item['subtotal'], 0, ',', '.') . "\n";
        }

        $lines .= "------------------------\n"
            . "Jumlah Order: *{$totalQty} item*\n"
            . "Estimasi Total: *Rp " . number_format($totalPrice, 0, ',', '.') . "*\n";

        return $lines;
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

    private function sendWhatsAppMessage(string $phone, string $message, ?string $imageUrl = null): array
    {
        $token = '';

        if (file_exists(base_path('.env'))) {
            $envContent = file_get_contents(base_path('.env'));
            if (preg_match('/^FONNTE_TOKEN=(.*)$/m', $envContent, $matches)) {
                $token = trim($matches[1], " \t\n\r\0\x0B\"'");
            }
        }

        if (empty($token)) {
            $token = trim((string) env('FONNTE_TOKEN', ''));
        }

        $payload = [
            'target'  => $phone,
            'message' => $imageUrl ? ($message . "\n\nLink File / QRIS:\n" . $imageUrl) : $message,
        ];

        if ($imageUrl) {
            $payload['url'] = $imageUrl;
        }

        try {
            $response = Http::withoutVerifying()
                ->withHeaders(['Authorization' => $token])
                ->post('https://api.fonnte.com/send', $payload);

            $resJson = $response->json() ?? ['raw' => $response->body()];

            if ($imageUrl && isset($resJson['status']) && $resJson['status'] === false && ($resJson['reason'] ?? '') !== 'unknown token') {
                unset($payload['url']);
                $retry = Http::withoutVerifying()
                    ->withHeaders(['Authorization' => $token])
                    ->post('https://api.fonnte.com/send', $payload);
                $resJson = $retry->json() ?? ['raw' => $retry->body()];
            }

            $resJson['token_preview'] = $token ? (substr($token, 0, 5) . '...' . substr($token, -3)) : 'EMPTY';
            return $resJson;
        } catch (\Exception $e) {
            Log::error('Fonnte Send Error: ' . $e->getMessage());
            return ['status' => false, 'error' => $e->getMessage()];
        }
    }

    /**
     * Mengambil daftar order_id dari transaksi WhatsApp yang baru saja lunas
     * untuk ditampilkan pada banner "Pembayaran Berhasil!" di layar POS Flutter.
     */
    public function pollPaidWhatsAppOrders(Request $request)
    {
        $user = $request->user();
        $storeId = $user?->store_id ?? 1;

        $cacheKey = "pos_wa_paid_orders_store_{$storeId}";
        $orderIds = Cache::pull($cacheKey, []);

        return response()->json([
            'data' => [
                'order_ids' => array_values($orderIds),
            ],
        ]);
    }
}