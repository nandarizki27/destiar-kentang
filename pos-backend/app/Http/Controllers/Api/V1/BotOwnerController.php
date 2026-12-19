<?php

namespace App\Http\Controllers\Api\V1;

use App\Http\Controllers\Controller;
use App\Models\CashierSession;
use App\Models\Expense;
use App\Models\Product;
use App\Models\Store;
use App\Models\User;
use Carbon\Carbon;
use Illuminate\Http\Request;
use Illuminate\Support\Facades\Cache;
use Illuminate\Support\Facades\DB;
use Illuminate\Support\Facades\Http;
use Illuminate\Support\Facades\Log;
use Illuminate\Support\Facades\Schema;
use Illuminate\Support\Facades\Storage;
use Illuminate\Support\Str;

class BotOwnerController extends Controller
{
    /**
     * Menangkap intent/pilihan Owner langsung saat pesan masuk di Webhook Router.
     */
    public function captureOwnerIntentFromWebhook(string $message): void
    {
        $clean = trim($message);
        if ($clean === '') {
            return;
        }

        $lower = strtolower($clean);

        if (in_array($lower, ['halo', 'hai', 'hi', 'menu', 'p', 'pagi', 'siang', 'sore', 'malam', 'mulai'])) {
            Cache::forget('wa_owner_waiting_period');
            Cache::forget('wa_owner_waiting_cashier');
            Cache::forget('wa_owner_invalid_date_error');
            Cache::forget('wa_owner_viewing_cashier_list');
            return;
        }

        // Jika Owner mengetik perintah tambah stok (format baku maupun bahasa sehari-hari), jangan ganggu state laporan
        if (preg_match('/\b(stok|tambah\s+stok|menambah\s+stok|update\s+stok)\b/i', $lower) && preg_match('/\d+/', $lower)) {
            return;
        }

        // Jika sedang di Menu Utama (tidak sedang menunggu input periode / filter kasir laporan)
        if (!Cache::get('wa_owner_waiting_period') && !Cache::get('wa_owner_waiting_cashier')) {
            if ($lower === '2' || str_contains($lower, 'menu 2') || str_contains($lower, 'cek stok') || str_contains($lower, 'cek produk')) {
                Cache::forget('wa_owner_invalid_date_error');
                Cache::forget('wa_owner_viewing_cashier_list');
                return;
            }

            if ($lower === '3' || str_contains($lower, 'menu 3') || str_contains($lower, 'daftar kasir')) {
                Cache::forget('wa_owner_invalid_date_error');
                Cache::put('wa_owner_viewing_cashier_list', true, now()->addMinutes(5));
                return;
            }

            if ($lower === '1' || str_contains($lower, 'menu 1') || str_contains($lower, 'laporan')) {
                Cache::put('wa_owner_waiting_period', true, now()->addMinutes(30));
                Cache::forget('wa_owner_waiting_cashier');
                Cache::forget('wa_owner_pending_period');
                Cache::forget('wa_owner_pending_custom_date');
                Cache::forget('wa_owner_last_sales_filter');
                Cache::forget('wa_owner_invalid_date_error');
                Cache::forget('wa_owner_viewing_cashier_list');
                return;
            }
        }

        // Deteksi input rentang tanggal Custom baik dengan spasi (01/09/2026 - 01/11/2026) maupun tanpa spasi (01/09/2026-01/11/2026)
        if (preg_match('/\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}\s*(?:-|s\/d|sampai|to)\s*\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}/i', $clean)) {
            $validation = $this->validateCustomDateRangeString($clean);
            if (isset($validation['error'])) {
                Cache::put('wa_owner_invalid_date_error', $validation['error'], now()->addMinutes(10));
                return;
            }

            Cache::forget('wa_owner_invalid_date_error');
            Cache::forget('wa_owner_viewing_cashier_list');
            Cache::forget('wa_owner_last_sales_filter');
            Cache::put('wa_owner_pending_period', 'custom', now()->addHours(2));
            Cache::put('wa_owner_pending_custom_date', $validation['normalized'], now()->addHours(2));
            Cache::forget('wa_owner_waiting_period');
            Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            return;
        }

        if (str_contains($lower, '30 hari') || str_contains($lower, '30_days') || str_contains($lower, 'sebulan')) {
            Cache::forget('wa_owner_invalid_date_error');
            Cache::forget('wa_owner_viewing_cashier_list');
            Cache::forget('wa_owner_last_sales_filter');
            Cache::put('wa_owner_pending_period', '30_days', now()->addHours(2));
            Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
            Cache::forget('wa_owner_waiting_period');
            Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            return;
        }

        if (str_contains($lower, '7 hari') || str_contains($lower, '7_days') || str_contains($lower, 'seminggu')) {
            Cache::forget('wa_owner_invalid_date_error');
            Cache::forget('wa_owner_viewing_cashier_list');
            Cache::forget('wa_owner_last_sales_filter');
            Cache::put('wa_owner_pending_period', '7_days', now()->addHours(2));
            Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
            Cache::forget('wa_owner_waiting_period');
            Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            return;
        }

        if (str_contains($lower, 'hari ini') || $lower === 'today' || $lower === 'harian') {
            Cache::forget('wa_owner_invalid_date_error');
            Cache::forget('wa_owner_viewing_cashier_list');
            Cache::forget('wa_owner_last_sales_filter');
            Cache::put('wa_owner_pending_period', 'today', now()->addHours(2));
            Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
            Cache::forget('wa_owner_waiting_period');
            Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            return;
        }

        if (Cache::get('wa_owner_waiting_period')) {
            if ($lower === '1') {
                Cache::forget('wa_owner_invalid_date_error');
                Cache::forget('wa_owner_viewing_cashier_list');
                Cache::forget('wa_owner_last_sales_filter');
                Cache::put('wa_owner_pending_period', 'today', now()->addHours(2));
                Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                Cache::forget('wa_owner_waiting_period');
                Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
                return;
            }
            if ($lower === '2') {
                Cache::forget('wa_owner_invalid_date_error');
                Cache::forget('wa_owner_viewing_cashier_list');
                Cache::forget('wa_owner_last_sales_filter');
                Cache::put('wa_owner_pending_period', '7_days', now()->addHours(2));
                Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                Cache::forget('wa_owner_waiting_period');
                Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
                return;
            }
            if ($lower === '3') {
                Cache::forget('wa_owner_invalid_date_error');
                Cache::forget('wa_owner_viewing_cashier_list');
                Cache::forget('wa_owner_last_sales_filter');
                Cache::put('wa_owner_pending_period', '30_days', now()->addHours(2));
                Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                Cache::forget('wa_owner_waiting_period');
                Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
                return;
            }
        }
    }

    /**
     * Tool `get_branches`
     * Endpoint: GET /api/v1/bot/owner/branches
     */
    public function getBranches()
    {
        $stores = Store::where('is_active', true)
            ->select(['id', 'name', 'slug', 'address', 'phone'])
            ->get();

        return response()->json([
            'status'          => 'success',
            'branches'        => $stores,
            'options_summary' => 'Daftar cabang toko yang aktif.',
        ], 200);
    }

    /**
     * Tool `get_cashiers`
     * Endpoint: GET/POST /api/v1/bot/owner/cashiers
     */
    public function getCashiers(Request $request)
    {
        $ownerMsg = $this->cleanOwnerMessage($request->input('owner_message') ?? $request->query('owner_message'));
        $lowerMsg = strtolower($ownerMsg);

        $cachedDateError = Cache::pull('wa_owner_invalid_date_error');
        if (!empty($cachedDateError)) {
            return response()->json([
                'status'                        => 'invalid_date_format',
                'message'                       => $cachedDateError,
                'formatted_cashier_filter_text' => $cachedDateError,
                'ai_instruction'                => 'PENTING: Rentang tanggal yang dimasukkan Owner TIDAK VALID / TERBALIK. Tampilkan persis isi message di atas dan minta Owner mengetik ulang tanggal dengan urutan yang benar (JANGAN menampilkan daftar filter kasir dulu!).',
            ], 200);
        }

        // Cek apakah Owner sedang memilih Menu 3 (Daftar Kasir) atau sedang di Langkah B (Pilih Filter Kasir Laporan)
        $isViewingCashierDirectory = Cache::pull('wa_owner_viewing_cashier_list', false)
            || str_contains($lowerMsg, 'daftar kasir')
            || str_contains($lowerMsg, 'menu 3')
            || ($lowerMsg === '3' && !Cache::get('wa_owner_waiting_period') && !Cache::get('wa_owner_waiting_cashier'));

        if (!$isViewingCashierDirectory && $ownerMsg !== '') {
            if (preg_match('/\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}\s*(?:-|s\/d|sampai|to)\s*\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}/i', $ownerMsg)) {
                $val = $this->validateCustomDateRangeString($ownerMsg);
                if (isset($val['error'])) {
                    return response()->json([
                        'status'                        => 'invalid_date_format',
                        'message'                       => $val['error'],
                        'formatted_cashier_filter_text' => $val['error'],
                        'ai_instruction'                => 'PENTING: Rentang tanggal yang dimasukkan Owner TIDAK VALID / TERBALIK. Tampilkan persis isi message di atas dan minta Owner mengetik ulang tanggal yang benar (JANGAN menampilkan daftar filter kasir dulu!).',
                    ], 200);
                }
                Cache::put('wa_owner_pending_period', 'custom', now()->addHours(2));
                Cache::put('wa_owner_pending_custom_date', $val['normalized'], now()->addHours(2));
                Cache::forget('wa_owner_waiting_period');
                Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            } elseif (Cache::get('wa_owner_waiting_period') || str_contains($lowerMsg, 'hari') || str_contains($lowerMsg, 'today') || str_contains($lowerMsg, 'sebulan') || str_contains($lowerMsg, 'seminggu')) {
                if ($lowerMsg === '3' || str_contains($lowerMsg, '30') || str_contains($lowerMsg, 'sebulan')) {
                    Cache::put('wa_owner_pending_period', '30_days', now()->addHours(2));
                    Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                } elseif ($lowerMsg === '2' || str_contains($lowerMsg, '7') || str_contains($lowerMsg, 'seminggu')) {
                    Cache::put('wa_owner_pending_period', '7_days', now()->addHours(2));
                    Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                } elseif ($lowerMsg === '1' || str_contains($lowerMsg, 'hari ini') || $lowerMsg === 'today') {
                    Cache::put('wa_owner_pending_period', 'today', now()->addHours(2));
                    Cache::put('wa_owner_pending_custom_date', '', now()->addHours(2));
                }
                Cache::forget('wa_owner_waiting_period');
                Cache::put('wa_owner_waiting_cashier', true, now()->addMinutes(30));
            }
        }

        $cashiers = User::role('cashier')
            ->where('is_active', true)
            ->orderBy('id', 'asc')
            ->get()
            ->values()
            ->map(function ($u, $idx) {
                $branchName = trim((string) ($u->branch_name ?? ''));
                $phone      = trim((string) ($u->phone ?? ''));
                $email      = trim((string) ($u->email ?? ''));
                $address    = trim((string) ($u->address ?? ''));

                $activeSession = CashierSession::where('user_id', $u->id)
                    ->where('status', 'open')
                    ->whereNull('closed_at')
                    ->latest('opened_at')
                    ->first();

                return [
                    'list_number'          => $idx + 1,
                    'filter_option_number' => $idx + 2,
                    'name'                 => $u->name,
                    'branch_name'          => $branchName,
                    'phone'                => $phone,
                    'email'                => $email,
                    'address'              => $address,
                    'session_status'       => $activeSession ? 'Sedang Buka Sesi' : 'Tutup Sesi',
                ];
            });

        $listLines = "👥 *DAFTAR KASIR TOKO*\n------------------------\n";
        if ($cashiers->isEmpty()) {
            $listLines .= "Belum ada data kasir aktif di database.";
        } else {
            foreach ($cashiers as $c) {
                $listLines .= "*{$c['list_number']}. {$c['name']}*\n"
                    . "   • Cabang:" . ($c['branch_name'] !== '' ? " {$c['branch_name']}" : "") . "\n"
                    . "   • No. HP:" . ($c['phone'] !== '' ? " {$c['phone']}" : "") . "\n"
                    . "   • Email:" . ($c['email'] !== '' ? " {$c['email']}" : "") . "\n"
                    . "   • Alamat Cabang:" . ($c['address'] !== '' ? " {$c['address']}" : "") . "\n"
                    . "   • Status Saat Ini: {$c['session_status']}\n\n";
            }
        }

        $filterLines = "👤 *PILIH FILTER KASIR*\n"
            . "Silakan pilih kasir yang ingin ditampilkan laporannya:\n\n"
            . "1. Semua Kasir\n";

        foreach ($cashiers as $c) {
            $branchSuffix = $c['branch_name'] !== '' ? " ({$c['branch_name']})" : "";
            $filterLines .= "{$c['filter_option_number']}. {$c['name']}{$branchSuffix}\n";
        }

        $filterLines .= "\n_Silakan balas dengan angka pilihan (1, 2, dst) atau ketik nama kasirnya._";

        $aiInstruction = $isViewingCashierDirectory
            ? 'PENTING: Owner sedang memilih Menu 3 (Daftar Kasir). WAJIB tampilkan persis isi formatted_cashiers_text apa adanya (bila Alamat Cabang kosong, biarkan kosong tanpa tambahan keterangan apa pun). JANGAN tampilkan formatted_cashier_filter_text dan JANGAN tampilkan Menu Utama!'
            : 'Jika Owner memilih Menu 3 (Daftar Kasir), tampilkan persis formatted_cashiers_text apa adanya. Jika sedang memilih filter kasir Laporan Penjualan, tampilkan persis formatted_cashier_filter_text.';

        return response()->json([
            'status'                        => 'success',
            'total_cashiers'                => $cashiers->count(),
            'cashiers'                      => $cashiers,
            'formatted_cashiers_text'       => rtrim($listLines),
            'formatted_cashier_filter_text' => trim($filterLines),
            'ai_instruction'                => $aiInstruction,
        ], 200);
    }

    /**
     * Tool `get_sales_report`
     * Endpoint: POST/GET /api/v1/bot/owner/sales-report
     */
    public function getSalesReport(Request $request)
    {
        $rawPeriod  = trim((string) ($request->input('period') ?? $request->query('period') ?? ''));
        $customDate = trim((string) ($request->input('custom_date') ?? $request->query('custom_date') ?? ''));
        $cashierIn  = trim((string) ($request->input('cashier_id') ?? $request->query('cashier_id') ?? ''));
        $ownerMsg   = $this->cleanOwnerMessage($request->input('owner_message') ?? $request->query('owner_message'));

        $cachedDateError = Cache::pull('wa_owner_invalid_date_error');
        if (!empty($cachedDateError)) {
            return response()->json([
                'status'                => 'invalid_date_format',
                'message'               => $cachedDateError,
                'formatted_report_text' => $cachedDateError,
            ], 200);
        }

        if (preg_match('/\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}\s*(?:-|s\/d|sampai|to)\s*\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}/i', $ownerMsg)) {
            $val = $this->validateCustomDateRangeString($ownerMsg);
            if (isset($val['error'])) {
                return response()->json([
                    'status'                => 'invalid_date_format',
                    'message'               => $val['error'],
                    'formatted_report_text' => $val['error'],
                ], 200);
            }
        }

        $pendingPeriod = Cache::get('wa_owner_pending_period');
        $pendingCustom = Cache::get('wa_owner_pending_custom_date', '');
        $lastState     = Cache::get('wa_owner_last_sales_filter', []);

        $fallbackPeriod = $pendingPeriod ?: ($lastState['period'] ?? 'today');
        $fallbackCustom = $pendingPeriod === 'custom'
            ? $pendingCustom
            : ($pendingPeriod ? '' : ($lastState['custom_date'] ?? ''));

        $normalizedPeriod = $this->normalizePeriodInput(
            $rawPeriod,
            $customDate,
            $ownerMsg,
            $fallbackPeriod,
            $fallbackCustom,
            !empty($pendingPeriod)
        );

        if (isset($normalizedPeriod['error'])) {
            return response()->json([
                'status'                => 'invalid_date_format',
                'message'               => $normalizedPeriod['error'],
                'formatted_report_text' => $normalizedPeriod['error'],
            ], 200);
        }

        $resolvedPeriod    = $normalizedPeriod['period'];
        $resolvedCustom    = $normalizedPeriod['custom_date'];
        $resolvedCashierIn = $this->normalizeCashierInput($cashierIn, $ownerMsg);

        $reportData = $this->buildClosedSessionsReportData($resolvedPeriod, $resolvedCustom, $resolvedCashierIn);
        if (isset($reportData['error'])) {
            return response()->json([
                'status'                => 'invalid_date_format',
                'message'               => $reportData['error'],
                'formatted_report_text' => $reportData['error'],
            ], 200);
        }

        Cache::put('wa_owner_last_sales_filter', [
            'period'      => $resolvedPeriod,
            'custom_date' => $resolvedCustom,
            'cashier_id'  => $resolvedCashierIn,
            'updated_at'  => now()->timestamp,
        ], now()->addHours(6));

        Cache::put('wa_owner_report_completed', true, now()->addHours(2));
        Cache::forget('wa_owner_waiting_period');
        Cache::forget('wa_owner_waiting_cashier');
        Cache::forget('wa_owner_pending_period');
        Cache::forget('wa_owner_pending_custom_date');

        return response()->json($reportData, 200);
    }

    /**
     * Tool `generate_report_file`
     * Endpoint: POST/GET /api/v1/bot/owner/generate-report-file
     */
    public function generateReportFile(Request $request)
    {
        $formatIn = strtolower(trim((string) ($request->input('format') ?? $request->query('format') ?? 'pdf')));
        $ownerMsg = strtolower($this->cleanOwnerMessage($request->input('owner_message') ?? $request->query('owner_message')));

        $hasPdfWord   = str_contains($ownerMsg, 'pdf');
        $hasExcelWord = str_contains($ownerMsg, 'excel') || str_contains($ownerMsg, 'xlsx') || str_contains($ownerMsg, 'csv');

        // Jika pesan Owner hanya menyebut salah satu format, ikuti kata tersebut.
        // Namun jika Owner mengetik "pdf dan excel" (keduanya ada), ikuti parameter $formatIn dari masing-masing tool call!
        if ($hasExcelWord && !$hasPdfWord) {
            $format = 'excel';
        } elseif ($hasPdfWord && !$hasExcelWord) {
            $format = 'pdf';
        } else {
            $format = in_array($formatIn, ['excel', 'xlsx', 'csv']) ? 'excel' : 'pdf';
        }

        $lastFilter    = Cache::get('wa_owner_last_sales_filter', []);
        $pendingPeriod = Cache::get('wa_owner_pending_period');
        $pendingCustom = Cache::get('wa_owner_pending_custom_date', '');

        $period     = $lastFilter['period'] ?? ($pendingPeriod ?: 'today');
        $customDate = $lastFilter['custom_date'] ?? $pendingCustom;
        $cashierIn  = $lastFilter['cashier_id'] ?? 'all';

        if (empty($lastFilter)) {
            $reqPeriod  = trim((string) ($request->input('period') ?? $request->query('period') ?? ''));
            $reqCustom  = trim((string) ($request->input('custom_date') ?? $request->query('custom_date') ?? ''));
            $reqCashier = trim((string) ($request->input('cashier_id') ?? $request->query('cashier_id') ?? ''));

            if ($reqPeriod !== '' && strtoupper($reqPeriod) !== 'AUTO') {
                $norm = $this->normalizePeriodInput($reqPeriod, $reqCustom, '', $period, $customDate, false);
                if (!isset($norm['error'])) {
                    $period     = $norm['period'];
                    $customDate = $norm['custom_date'];
                }
            }

            if ($reqCashier !== '' && strtoupper($reqCashier) !== 'AUTO') {
                $cashierIn = $this->normalizeCashierInput($reqCashier, '');
            }
        }

        $reportData = $this->buildClosedSessionsReportData($period, $customDate, $cashierIn);
        if (isset($reportData['error'])) {
            return response()->json(['status' => 'error', 'message' => $reportData['error']], 200);
        }

        $timestamp   = Carbon::now('Asia/Jakarta')->format('Ymd_His');
        $uniqueCode  = strtolower(Str::random(4));
        $slugCashier = Str::slug($reportData['cashier_filter'] ?? 'semua-kasir');
        $slugPeriod  = Str::slug($period === 'custom' ? str_replace('/', '-', $customDate) : $period);

        if ($format === 'excel') {
            $baseName    = "Laporan_Penjualan_Sesi_{$slugPeriod}_{$slugCashier}_{$timestamp}_{$uniqueCode}.xlsx";
            $relPath     = "reports/{$baseName}";
            $xlsxBinary  = $this->buildSalesReportXlsxBinary($reportData, $reportData['sessions'] ?? []);
            Storage::disk('public')->put($relPath, $xlsxBinary);
            $formatLabel = 'EXCEL';
        } else {
            $baseName    = "Laporan_Penjualan_Sesi_{$slugPeriod}_{$slugCashier}_{$timestamp}_{$uniqueCode}.pdf";
            $relPath     = "reports/{$baseName}";
            $pdfBinary   = $this->generateSalesReportPdfBinary($reportData);
            Storage::disk('public')->put($relPath, $pdfBinary);
            $formatLabel = 'PDF';
        }

        $metaPayload = [
            'format'      => $format,
            'period'      => $period,
            'custom_date' => $customDate,
            'cashier_id'  => $cashierIn,
            'created_at'  => Carbon::now('Asia/Jakarta')->format('d/m/Y H:i') . ' WIB',
        ];

        Cache::put("wa_report_meta_{$baseName}", $metaPayload, now()->addDays(14));
        Cache::put('wa_owner_report_completed', true, now()->addHours(2));
        Storage::disk('public')->put("reports/{$baseName}.meta.json", json_encode($metaPayload));

        $downloadBase = $this->getPublicBaseUrl($request) . '/api/v1/bot/owner/download';
        $fileUrl      = "{$downloadBase}/{$baseName}";

        $singleReplyText = "📎 Berikut file *Laporan Penjualan & Pengeluaran ({$formatLabel})*\n"
            . "• Periode: *{$reportData['period_label']}*\n"
            . "• Kasir: *{$reportData['cashier_filter']}*\n\n"
            . "🔗 Tautan Unduh: {$fileUrl}";

        return response()->json([
            'status'                 => 'success',
            'format'                 => $formatLabel,
            'period_label'           => $reportData['period_label'],
            'cashier_filter'         => $reportData['cashier_filter'],
            'file_url'               => $fileUrl,
            'formatted_file_message' => $singleReplyText,
            'ai_instruction'         => "WAJIB tampilkan persis isi formatted_file_message ini! Untuk format {$formatLabel}, pastikan menggunakan URL: {$fileUrl}",
        ], 200);
    }

    /**
     * Endpoint Buka PDF / Download Excel (.pdf & .xlsx)
     * Endpoint: GET /api/v1/bot/owner/download/{filename}
     */
    public function downloadReportFile(Request $request, string $filename)
    {
        $safeName = basename($filename);
        $relPath  = "reports/{$safeName}";
        $ext      = strtolower(pathinfo($safeName, PATHINFO_EXTENSION));

        $meta = Cache::get("wa_report_meta_{$safeName}");
        if (!$meta && Storage::disk('public')->exists("reports/{$safeName}.meta.json")) {
            $meta = json_decode(Storage::disk('public')->get("reports/{$safeName}.meta.json"), true);
        }
        if (!$meta) {
            $meta = Cache::get('wa_owner_last_sales_filter', []);
        }

        $period     = $meta['period'] ?? 'today';
        $customDate = $meta['custom_date'] ?? '';
        $cashierIn  = $meta['cashier_id'] ?? 'all';

        if ($ext === 'xlsx' || $ext === 'csv') {
            if (!Storage::disk('public')->exists($relPath)) {
                $reportData = $this->buildClosedSessionsReportData($period, $customDate, $cashierIn);
                if (!isset($reportData['error'])) {
                    $xlsxBinary = $this->buildSalesReportXlsxBinary($reportData, $reportData['sessions'] ?? []);
                    Storage::disk('public')->put($relPath, $xlsxBinary);
                } else {
                    abort(404, 'File Excel tidak ditemukan.');
                }
            }

            $fullPath = Storage::disk('public')->path($relPath);

            return response()->download($fullPath, $safeName, [
                'Content-Type'                => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
                'Cache-Control'               => 'private, max-age=3600',
                'Access-Control-Allow-Origin' => '*',
            ]);
        }

        $reportData = $this->buildClosedSessionsReportData($period, $customDate, $cashierIn);
        if (!isset($reportData['error'])) {
            $pdfBinary = $this->generateSalesReportPdfBinary($reportData);
            Storage::disk('public')->put($relPath, $pdfBinary);
        } elseif (!Storage::disk('public')->exists($relPath)) {
            abort(404, 'File PDF tidak ditemukan.');
        }

        $fullPath    = Storage::disk('public')->path($relPath);
        $disposition = $request->boolean('dl') ? 'attachment' : 'inline';

        $response = response()->file($fullPath, [
            'Content-Type'                => 'application/pdf',
            'Content-Disposition'         => $disposition . '; filename="' . $safeName . '"',
            'Accept-Ranges'               => 'bytes',
            'Cache-Control'               => 'public, max-age=3600',
            'Access-Control-Allow-Origin' => '*',
        ]);

        $response->headers->remove('X-Frame-Options');
        $response->headers->remove('Content-Security-Policy');
        $response->headers->remove('X-Content-Type-Options');

        return $response;
    }

    /**
     * Tool `get_stock_info`
     * Endpoint: GET/POST /api/v1/bot/owner/stock-info
     */
    public function getStockInfo(Request $request)
    {
        $products = Product::where('is_active', true)
            ->with(['category', 'stock'])
            ->orderBy('category_id', 'asc')
            ->orderBy('name', 'asc')
            ->get()
            ->map(function ($p) {
                $qty       = (int) ($p->stock?->quantity ?? 0);
                $minAlert  = (int) ($p->stock?->min_stock_alert ?? 0);
                $threshold = $minAlert > 0 ? $minAlert : 10;
                $catName   = $p->category?->name ?? 'Menu Utama';
                $priceFmt  = 'Rp ' . number_format((int) $p->price, 0, ',', '.');

                return [
                    'name'            => $p->name,
                    'category'        => $catName,
                    'price'           => (int) $p->price,
                    'price_fmt'       => $priceFmt,
                    'stock'           => $qty,
                    'min_stock_alert' => $threshold,
                    'is_critical'     => $qty <= $threshold,
                ];
            })
            ->values();

        $criticalStocks = $products->where('is_critical', true)->values();

        $text = "📦 *DAFTAR PRODUK & STOK TOKO*\n------------------------\n";
        foreach ($products->groupBy('category') as $catName => $items) {
            $text .= "\n🏷️ *Kategori: {$catName}*\n";
            foreach ($items as $item) {
                $warn = $item['is_critical'] ? " ⚠️ *(Stok Menipis!)*" : "";
                $text .= "• *{$item['name']}* — {$item['price_fmt']} | Stok: *{$item['stock']} pcs*{$warn}\n";
            }
        }

        if ($criticalStocks->isNotEmpty()) {
            $text .= "\n------------------------\n⚠️ *PERHATIAN: Terdapat {$criticalStocks->count()} produk dengan stok menipis!*\n";
            foreach ($criticalStocks as $cs) {
                $text .= "• *{$cs['name']}* (Kategori: {$cs['category']}) — Sisa *{$cs['stock']} pcs*\n";
            }
        } else {
            $text .= "\n------------------------\n✅ *Seluruh stok produk saat ini dalam kondisi aman.*\n";
        }

        $text .= "\n💡 _Untuk menambah stok produk, silakan ketik:_\n*Stok [Nama Produk] [Jumlah Tambahan]*\n_(Contoh: Stok Cimol Balado 50 atau \"Tambah stok cimol balado 50\")_";

        return response()->json([
            'status'               => 'success',
            'total_products'       => $products->count(),
            'critical_count'       => $criticalStocks->count(),
            'critical_stocks'      => $criticalStocks,
            'all_products'         => $products,
            'formatted_stock_text' => $text,
            'ai_instruction'       => 'PENTING: Tampilkan persis isi formatted_stock_text apa adanya kepada Owner. JANGAN menampilkan Menu Utama!',
        ], 200);
    }

    /**
     * Tool `update_stock`
     * Endpoint: POST/GET /api/v1/bot/owner/update-stock
     */
    public function updateStock(Request $request)
    {
        $ownerMsg      = $this->cleanOwnerMessage($request->input('owner_message') ?? $request->query('owner_message'));
        $aiProductName = trim(str_replace('_', ' ', urldecode((string) ($request->input('product_name') ?? $request->query('product_name') ?? ''))));
        $aiQtyToAdd    = (int) ($request->input('qty_to_add') ?? $request->query('qty_to_add') ?? 0);

        if (in_array(strtoupper($aiProductName), ['AUTO', 'NULL', 'UNDEFINED', '-'])) {
            $aiProductName = '';
        }

        $extracted            = $this->extractProductAndQtyForStockUpdate($ownerMsg, $aiProductName, $aiQtyToAdd);
        $product              = $extracted['product'];
        $requestedProductName = $extracted['requested_name'];
        $qtyToAdd             = $extracted['qty'];

        if (($product === null && $requestedProductName === '') || $qtyToAdd <= 0) {
            return response()->json([
                'status'         => 'invalid_format',
                'message'        => "⚠️ *FORMAT PERINTAH BELUM SESUAI*\n\nMohon sebutkan *nama produk* dan *jumlah stok tambahan* yang ingin dimasukkan.\n\n_Contoh:_\n• *Stok Cimol Pedas 10*\n• *stok cimol balado 50*\n• *Saya mau menambah stok untuk produk cimol pedas 10*",
                'ai_instruction' => 'PENTING: Tampilkan persis isi field message di atas dan JANGAN mengatakan stok berhasil ditambahkan!',
            ], 200);
        }

        if (!$product) {
            $availableNames = Product::where('is_active', true)->orderBy('name')->pluck('name')->implode(', ');
            return response()->json([
                'status'             => 'product_not_found',
                'message'            => "⚠️ Produk *'{$requestedProductName}'* tidak ditemukan di database.\n\nDaftar produk yang tersedia:\n*{$availableNames}*\n\nSilakan ketik kembali nama produk beserta jumlah tambahannya _(Contoh: Stok Cimol Balado 50)_.",
                'available_products' => $availableNames,
                'ai_instruction'     => 'Tampilkan persis isi field message di atas.',
            ], 200);
        }

        $oldStock  = 0;
        $newStock  = 0;
        $ownerUser = User::role('owner')->where('is_active', true)->first() ?? User::role('owner')->first();

        DB::transaction(function () use ($product, $qtyToAdd, $ownerUser, &$oldStock, &$newStock) {
            $product->load('stock');
            if ($product->stock) {
                $oldStock = (int) $product->stock->quantity;
                $product->stock->increment('quantity', $qtyToAdd);
                $newStock = $oldStock + $qtyToAdd;
            } else {
                $oldStock = 0;
                $newStock = $qtyToAdd;
                $product->stock()->create([
                    'product_id'      => $product->id,
                    'quantity'        => $qtyToAdd,
                    'min_stock_alert' => 10,
                ]);
            }

            if (Schema::hasTable('stock_movements')) {
                DB::table('stock_movements')->insert([
                    'product_id'      => $product->id,
                    'type'            => 'in',
                    'quantity'        => $qtyToAdd,
                    'quantity_before' => $oldStock,
                    'quantity_after'  => $newStock,
                    'reference_type'  => 'whatsapp_bot',
                    'reference_id'    => null,
                    'note'            => 'Tambah stok oleh Owner via WhatsApp Bot',
                    'created_by'      => $ownerUser?->id,
                    'created_at'      => now(),
                    'updated_at'      => now(),
                ]);
            }
        });

        Cache::forget("wa_low_stock_notified_qty_{$product->id}");
        Cache::forget("dashboard:overview:{$product->store_id}");

        $catName  = $product->category?->name ?? 'Menu Utama';
        $priceFmt = 'Rp ' . number_format((int) $product->price, 0, ',', '.');

        $successMsg = "✅ *STOK BERHASIL DIPERBARUI*\n\n"
            . "• Nama Produk: *{$product->name}*\n"
            . "• Kategori: {$catName}\n"
            . "• Harga: {$priceFmt}\n"
            . "• Stok Sebelumnya: {$oldStock} pcs\n"
            . "• Jumlah Ditambahkan: +{$qtyToAdd} pcs\n"
            . "• *Total Stok Sekarang: {$newStock} pcs*";

        return response()->json([
            'status'         => 'success',
            'product_name'   => $product->name,
            'category'       => $catName,
            'price_fmt'      => $priceFmt,
            'old_stock'      => $oldStock,
            'added_qty'      => $qtyToAdd,
            'new_stock'      => $newStock,
            'message'        => $successMsg,
            'ai_instruction' => 'Tampilkan persis isi field message kepada Owner.',
        ], 200);
    }

    /**
     * Mengekstrak produk dan jumlah tambahan stok baik dari format "Stok [Produk] [Jumlah]"
     * maupun dari kalimat natural manusia seperti "saya mau menambah stok untuk produk cimol pedas 10 ya..."
     */
    private function extractProductAndQtyForStockUpdate(string $ownerMsg, string $aiProductName, int $aiQtyToAdd): array
    {
        $cleanMsg = trim(preg_replace('/\s+/', ' ', $ownerMsg));
        $lowerMsg = strtolower($cleanMsg);

        $qty = 0;
        if (preg_match_all('/\b(\d+)\b/', $lowerMsg, $numMatches) && !empty($numMatches[1])) {
            $qty = (int) end($numMatches[1]);
        }
        if ($qty <= 0 && $aiQtyToAdd > 0) {
            $qty = $aiQtyToAdd;
        }

        $products = Product::where('is_active', true)
            ->with(['stock', 'category'])
            ->get()
            ->sortByDesc(fn($p) => strlen(trim($p->name)))
            ->values();

        foreach ($products as $prod) {
            $pLower = strtolower(trim($prod->name));
            if ($pLower !== '' && preg_match('/\b' . preg_quote($pLower, '/') . '\b/i', $lowerMsg)) {
                return [
                    'product'        => $prod,
                    'requested_name' => $prod->name,
                    'qty'            => $qty,
                ];
            }
        }

        if ($aiProductName !== '') {
            $matchedFromAi = $this->findExactOrBestProduct($aiProductName);
            if ($matchedFromAi) {
                return [
                    'product'        => $matchedFromAi,
                    'requested_name' => $matchedFromAi->name,
                    'qty'            => $qty,
                ];
            }
        }

        $candidateName = $cleanMsg;

        $candidateName = preg_replace(
            '/^(?:halo|hai|kak|min|bot|tolong|mohon|saya|aku|kami)?\s*(?:mau|ingin|minta|tolong)?\s*(?:menambahkan|menambah|tambahin|tambahkan|tambah|update|masukin|masukkan|isi|set)?\s*(?:jumlah\s+)?(?:stok\s+)?(?:untuk\s+|buat\s+)?(?:produk\s+|menu\s+|barang\s+|item\s+)?(?:stok\s+)?/i',
            '',
            $candidateName
        );

        $candidateName = preg_replace(
            '/\s*(?:sebanyak|sejumlah|senilai|tambah|ditambah|\+)?\s*\b\d+\b\s*(?:pcs|porsi|bungkus|item|buah|biji|pack)?\s*(?:ya+.*|dong.*|kak.*|min.*|terima\s*kasih.*|makasih.*|[\.\!\?]+)*$/i',
            '',
            $candidateName
        );

        $candidateName = trim($candidateName, " \t\n\r\0\x0B.,!?:;\"'-_");

        if ($candidateName === '' && $aiProductName !== '') {
            $candidateName = $aiProductName;
        }

        if ($candidateName !== '') {
            $matchedCandidate = $this->findExactOrBestProduct($candidateName);
            if ($matchedCandidate) {
                return [
                    'product'        => $matchedCandidate,
                    'requested_name' => $matchedCandidate->name,
                    'qty'            => $qty,
                ];
            }
        }

        return [
            'product'        => null,
            'requested_name' => $candidateName,
            'qty'            => $qty,
        ];
    }

    /**
     * FITUR 4: Pengecekan & Pengiriman Notifikasi Otomatis ke WhatsApp Owner Saat Ada Stok Menipis
     */
    public function checkAndNotifyLowStockToOwner(): array
    {
        $notifiedProducts = [];

        try {
            $owners = User::role('owner')
                ->where('is_active', true)
                ->whereNotNull('phone')
                ->get();

            if ($owners->isEmpty()) {
                return ['status' => 'skipped', 'reason' => 'no active owner phone'];
            }

            $products = Product::where('is_active', true)
                ->with(['stock', 'category'])
                ->get();

            $newLowStockItems = [];

            foreach ($products as $prod) {
                $qty       = (int) ($prod->stock?->quantity ?? 0);
                $minAlert  = (int) ($prod->stock?->min_stock_alert ?? 0);
                $threshold = $minAlert > 0 ? $minAlert : 10;
                $cacheKey  = "wa_low_stock_notified_qty_{$prod->id}";

                if ($qty <= $threshold) {
                    $lastNotifiedQty = Cache::get($cacheKey);

                    if ($lastNotifiedQty === null || ($qty === 0 && (int) $lastNotifiedQty > 0)) {
                        $catName  = $prod->category?->name ?? 'Menu Utama';
                        $priceFmt = 'Rp ' . number_format((int) $prod->price, 0, ',', '.');

                        $newLowStockItems[] = [
                            'name'      => $prod->name,
                            'category'  => $catName,
                            'price_fmt' => $priceFmt,
                            'qty'       => $qty,
                            'threshold' => $threshold,
                        ];

                        Cache::put($cacheKey, $qty, now()->addDays(7));
                        $notifiedProducts[] = "{$prod->name} ({$qty} pcs)";
                    }
                } else {
                    if (Cache::has($cacheKey)) {
                        Cache::forget($cacheKey);
                    }
                }
            }

            if (!empty($newLowStockItems)) {
                $alertLines = "";
                foreach ($newLowStockItems as $item) {
                    $statusLabel = $item['qty'] <= 0 ? "🚨 *HABIS (0 pcs)*" : "⚠️ *Tersisa {$item['qty']} pcs*";
                    $alertLines .= "• *{$item['name']}* (Kategori: *{$item['category']}*)\n"
                        . "  Harga: {$item['price_fmt']} | Stok Saat Ini: {$statusLabel} _(Batas Min: {$item['threshold']} pcs)_\n\n";
                }

                $sampleProd = $newLowStockItems[0]['name'];
                $alertMessage = "⚠️ *LAPORAN PERINGATAN STOK MENIPIS*\n"
                    . "Halo Owner, sistem mendeteksi terdapat produk dengan stok yang menipis / habis:\n"
                    . "------------------------\n"
                    . $alertLines
                    . "------------------------\n"
                    . "💡 _Untuk langsung menambahkan stok melalui WhatsApp, silakan balas dengan ketik:_\n"
                    . "*Stok {$sampleProd} 50*";

                foreach ($owners as $owner) {
                    $ownerPhone = $this->toLocalPhone((string) $owner->phone);
                    if (!empty($ownerPhone)) {
                        $this->sendFonnteMessage($ownerPhone, $alertMessage);
                    }
                }
            }
        } catch (\Throwable $e) {
            Log::error('checkAndNotifyLowStockToOwner Error: ' . $e->getMessage());
        }

        return [
            'notified_products' => $notifiedProducts,
        ];
    }

    /**
     * Menyusun data Laporan Penjualan & Pengeluaran berdasarkan Sesi Kasir yang SUDAH TUTUP (`status = 'closed'`).
     */
    private function buildClosedSessionsReportData(string $period, string $customDate, string $cashierIn): array
    {
        $dateFilter = $this->resolvePeriodDates($period, $customDate);
        if (isset($dateFilter['error'])) {
            return ['error' => $dateFilter['error']];
        }

        [$startDate, $endDate, $periodLabel] = [$dateFilter['start'], $dateFilter['end'], $dateFilter['label']];

        $sessionsQuery = CashierSession::with([
                'cashier',
                'expenses',
                'orders' => fn($q) => $q->where('status', 'paid')->with('items'),
            ])
            ->where(function ($q) {
                $q->where('status', 'closed')->orWhereNotNull('closed_at');
            })
            ->whereNotNull('closed_at');

        $cashierFilterLabel = 'Semua Kasir';
        $resolvedCashier    = $this->resolveCashierUser($cashierIn);

        if ($resolvedCashier) {
            $sessionsQuery->where('user_id', $resolvedCashier->id);
            $branchStr          = trim((string) ($resolvedCashier->branch_name ?? ''));
            $cashierFilterLabel = $branchStr !== ''
                ? "{$resolvedCashier->name} ({$branchStr})"
                : $resolvedCashier->name;
        }

        $startWib = $startDate->copy()->timezone('Asia/Jakarta')->startOfDay();
        $endWib   = $endDate->copy()->timezone('Asia/Jakarta')->endOfDay();

        $closedSessions = $sessionsQuery->orderBy('closed_at', 'desc')
            ->get()
            ->filter(function (CashierSession $s) use ($startWib, $endWib) {
                $closedWib = $s->closed_at ? Carbon::parse($s->closed_at)->timezone('Asia/Jakarta') : null;
                $openedWib = $s->opened_at ? Carbon::parse($s->opened_at)->timezone('Asia/Jakarta') : null;

                return ($closedWib && $closedWib->betweenIncluded($startWib, $endWib))
                    || ($openedWib && $openedWib->betweenIncluded($startWib, $endWib));
            })
            ->values();

        $totalOpeningBalance = 0;
        $totalCashSales      = 0;
        $totalQrisSales      = 0;
        $totalRevenue        = 0;
        $totalExpenses       = 0;
        $totalNetProfit      = 0;
        $totalTransactions   = 0;
        $totalItemsSold      = 0;
        $sessionsFormatted   = [];

        foreach ($closedSessions as $session) {
            $cashierUser = $session->cashier ?? User::find($session->user_id);
            $cashierName = $cashierUser?->name ?? 'Kasir';
            $branchName  = !empty($cashierUser?->branch_name) ? $cashierUser->branch_name : 'Cabang Utama';

            $sessionOrders = $session->orders;

            $openingBal = (int) ($session->opening_balance ?? 0);
            $cashSales  = (int) $sessionOrders->where('payment_method', 'cash')->sum('total');
            $qrisSales  = (int) $sessionOrders->where('payment_method', 'qris')->sum('total');
            $revenue    = $cashSales + $qrisSales;
            $txCount    = $sessionOrders->count();
            $itemsCount = (int) $sessionOrders->sum(fn($o) => $o->items->sum('quantity'));

            $sessionExpAmt = (int) $session->expenses->sum('amount');
            $expenseItems  = $session->expenses->map(function (Expense $exp) {
                return [
                    'description' => $exp->description ?: 'Pengeluaran Kas',
                    'amount'      => (int) $exp->amount,
                    'amount_fmt'  => 'Rp ' . number_format((int) $exp->amount, 0, ',', '.'),
                ];
            })->values()->toArray();

            $netProfit = $revenue - $sessionExpAmt;

            $expectedBal = $session->expected_balance !== null
                ? (int) $session->expected_balance
                : ($openingBal + $cashSales - $sessionExpAmt);
            $closingBal  = (int) ($session->closing_balance ?? 0);
            $diffBal     = $session->difference !== null
                ? (int) $session->difference
                : ($closingBal - $expectedBal);

            $diffLabel  = 'Sesuai (Rp 0)';
            $diffStatus = 'Sesuai';
            $diffAmount = '(Rp 0)';
            if ($diffBal < 0) {
                $diffStatus = 'Kurang';
                $diffAmount = '(-Rp ' . number_format(abs($diffBal), 0, ',', '.') . ')';
                $diffLabel  = "{$diffStatus} {$diffAmount}";
            } elseif ($diffBal > 0) {
                $diffStatus = 'Lebih';
                $diffAmount = '(+Rp ' . number_format($diffBal, 0, ',', '.') . ')';
                $diffLabel  = "{$diffStatus} {$diffAmount}";
            }

            $openedAtCarbon = $session->opened_at ? Carbon::parse($session->opened_at)->timezone('Asia/Jakarta') : null;
            $closedAtCarbon = $session->closed_at ? Carbon::parse($session->closed_at)->timezone('Asia/Jakarta') : null;

            $periodLine1 = '-';
            $periodLine2 = '';

            if ($openedAtCarbon && $closedAtCarbon) {
                if ($openedAtCarbon->isSameDay($closedAtCarbon)) {
                    $sessionPeriod = $openedAtCarbon->format('d M Y H:i') . ' - ' . $closedAtCarbon->format('H:i') . ' WIB';
                    $compactPeriod = $openedAtCarbon->format('d M Y, H:i') . ' - ' . $closedAtCarbon->format('H:i');
                    $periodLine1   = $openedAtCarbon->format('d M Y');
                    $periodLine2   = $openedAtCarbon->format('H:i') . ' - ' . $closedAtCarbon->format('H:i') . ' WIB';
                } else {
                    $sessionPeriod = $openedAtCarbon->format('d M Y, H:i') . ' - ' . $closedAtCarbon->format('d M Y, H:i') . ' WIB';
                    $compactPeriod = $openedAtCarbon->format('d M Y, H:i') . ' - ' . $closedAtCarbon->format('d M Y, H:i');
                    $periodLine1   = $openedAtCarbon->format('d M Y, H:i') . ' -';
                    $periodLine2   = $closedAtCarbon->format('d M Y, H:i') . ' WIB';
                }
            } else {
                $sessionPeriod = '-';
                $compactPeriod = '-';
            }

            $noteText = !empty(trim((string) $session->note)) ? trim((string) $session->note) : '-';

            $totalOpeningBalance += $openingBal;
            $totalCashSales      += $cashSales;
            $totalQrisSales      += $qrisSales;
            $totalRevenue        += $revenue;
            $totalExpenses       += $sessionExpAmt;
            $totalNetProfit      += $netProfit;
            $totalTransactions   += $txCount;
            $totalItemsSold      += $itemsCount;

            $sessionsFormatted[] = [
                'cashier_name'         => $cashierName,
                'branch_name'          => $branchName,
                'session_period'       => $sessionPeriod,
                'compact_period'       => $compactPeriod,
                'period_line_1'        => $periodLine1,
                'period_line_2'        => $periodLine2,
                'opening_balance'      => $openingBal,
                'opening_balance_fmt'  => 'Rp ' . number_format($openingBal, 0, ',', '.'),
                'cash_sales'           => $cashSales,
                'cash_sales_fmt'       => 'Rp ' . number_format($cashSales, 0, ',', '.'),
                'qris_sales'           => $qrisSales,
                'qris_sales_fmt'       => 'Rp ' . number_format($qrisSales, 0, ',', '.'),
                'total_revenue'        => $revenue,
                'total_revenue_fmt'    => 'Rp ' . number_format($revenue, 0, ',', '.'),
                'expenses'             => $sessionExpAmt,
                'expenses_fmt'         => 'Rp ' . number_format($sessionExpAmt, 0, ',', '.'),
                'expense_details'      => $expenseItems,
                'net_profit'           => $netProfit,
                'net_profit_fmt'       => 'Rp ' . number_format($netProfit, 0, ',', '.'),
                'expected_balance'     => $expectedBal,
                'expected_balance_fmt' => 'Rp ' . number_format($expectedBal, 0, ',', '.'),
                'closing_balance'      => $closingBal,
                'closing_balance_fmt'  => 'Rp ' . number_format($closingBal, 0, ',', '.'),
                'difference'           => $diffBal,
                'difference_status'    => $diffStatus,
                'difference_amount'    => $diffAmount,
                'difference_label'     => $diffLabel,
                'total_transactions'   => $txCount,
                'total_items'          => $itemsCount,
                'note'                 => $noteText,
            ];
        }

        $totalSessionsCount = count($sessionsFormatted);

        $reportText = "📊 *LAPORAN PENJUALAN & PENGELUARAN*\n"
            . "_(Berdasarkan Sesi Kasir yang Sudah Ditutup)_\n"
            . "------------------------\n"
            . "📅 *Periode:* {$periodLabel}\n"
            . "👤 *Filter Kasir:* {$cashierFilterLabel}\n"
            . "🗂️ *Jumlah Sesi Tutup:* {$totalSessionsCount} Sesi\n"
            . "------------------------\n";

        if (empty($sessionsFormatted)) {
            $reportText .= "ℹ️ _Belum ada sesi kasir yang ditutup pada periode dan filter ini._\n"
                . "_(Catatan: Transaksi yang sedang berlangsung baru akan masuk ke laporan setelah kasir menutup sesi shift-nya)._\n\n"
                . "📥 Jika tetap ingin mengunduh ringkasan laporan ini dalam bentuk *PDF* atau *EXCEL*, silakan balas *'PDF'* atau *'EXCEL'*.";
        } else {
            $reportText .= "💰 *RINGKASAN TOTAL PERFORMA:*\n"
                . "• Total Modal Awal: *Rp " . number_format($totalOpeningBalance, 0, ',', '.') . "*\n"
                . "• Total Penjualan Tunai: *Rp " . number_format($totalCashSales, 0, ',', '.') . "*\n"
                . "• Total Penjualan QRIS: *Rp " . number_format($totalQrisSales, 0, ',', '.') . "*\n"
                . "• Total Pendapatan: *Rp " . number_format($totalRevenue, 0, ',', '.') . "*\n"
                . "• Total Pengeluaran: *Rp " . number_format($totalExpenses, 0, ',', '.') . "*\n"
                . "• Total Laba Bersih: *Rp " . number_format($totalNetProfit, 0, ',', '.') . "*\n"
                . "• Total Transaksi: *{$totalTransactions} Transaksi* ({$totalItemsSold} Item)\n"
                . "------------------------\n"
                . "📋 *RINCIAN PER SESI SHIFT KASIR:*\n\n";

            // Tampilkan maksimal 5 sesi di chat WhatsApp, sisanya diarahkan ke PDF / EXCEL
            $maxChatSessions = 5;
            $sessionsForChat = array_slice($sessionsFormatted, 0, $maxChatSessions);

            foreach ($sessionsForChat as $idx => $s) {
                $no = $idx + 1;
                $reportText .= "*{$no}. {$s['cashier_name']} ({$s['branch_name']})*\n"
                    . "   • Sesi Operasional: {$s['session_period']}\n"
                    . "   • Modal Awal: {$s['opening_balance_fmt']}\n"
                    . "   • Penjualan Tunai: {$s['cash_sales_fmt']}\n"
                    . "   • Penjualan QRIS: {$s['qris_sales_fmt']}\n"
                    . "   • Total Pendapatan: *{$s['total_revenue_fmt']}*\n"
                    . "   • Pengeluaran: {$s['expenses_fmt']}\n";

                if (!empty($s['expense_details'])) {
                    foreach ($s['expense_details'] as $expItem) {
                        $reportText .= "     - _{$expItem['description']}: {$expItem['amount_fmt']}_\n";
                    }
                }

                $reportText .= "   • Laba Bersih: *{$s['net_profit_fmt']}*\n"
                    . "   • Total Transaksi: {$s['total_transactions']} transaksi ({$s['total_items']} item)\n"
                    . "   • Kas Sistem / Aktual: {$s['expected_balance_fmt']} / {$s['closing_balance_fmt']} ({$s['difference_label']})\n"
                    . "   • Catatan: _{$s['note']}_\n\n";
            }

            if ($totalSessionsCount > $maxChatSessions) {
                $remaining = $totalSessionsCount - $maxChatSessions;
                $reportText .= "_(Menampilkan {$maxChatSessions} sesi terbaru. {$remaining} sesi lainnya beserta seluruh {$totalSessionsCount} sesi lengkap dapat dilihat pada cetakan file PDF / EXCEL di bawah ini)._\n\n";
            }

            $reportText .= "------------------------\n"
                . "📥 Apakah Anda ingin mencetak/mengunduh laporan lengkap ini dalam bentuk *PDF* atau *EXCEL*?\n"
                . "_(Silakan balas *'PDF'* atau *'EXCEL'*)_";
        }

        return [
            'status'                    => 'success',
            'period_code'               => $period,
            'period_label'              => $periodLabel,
            'custom_date'               => $customDate,
            'cashier_filter'            => $cashierFilterLabel,
            'total_sessions'            => $totalSessionsCount,
            'total_opening_balance'     => $totalOpeningBalance,
            'total_opening_balance_fmt' => 'Rp ' . number_format($totalOpeningBalance, 0, ',', '.'),
            'total_cash_sales'          => $totalCashSales,
            'total_cash_sales_fmt'      => 'Rp ' . number_format($totalCashSales, 0, ',', '.'),
            'total_qris_sales'          => $totalQrisSales,
            'total_qris_sales_fmt'      => 'Rp ' . number_format($totalQrisSales, 0, ',', '.'),
            'total_revenue'             => $totalRevenue,
            'total_revenue_fmt'         => 'Rp ' . number_format($totalRevenue, 0, ',', '.'),
            'total_expenses'            => $totalExpenses,
            'total_expenses_fmt'        => 'Rp ' . number_format($totalExpenses, 0, ',', '.'),
            'total_net_profit'          => $totalNetProfit,
            'total_net_profit_fmt'      => 'Rp ' . number_format($totalNetProfit, 0, ',', '.'),
            'total_transactions'        => $totalTransactions,
            'total_items'               => $totalItemsSold,
            'sessions'                  => $sessionsFormatted,
            'formatted_report_text'     => trim($reportText),
        ];
    }

    /**
     * Generator File PDF Asli (.pdf) dengan 14 Kolom Lengkap:
     * - Margin bottom yang proporsional pada judul RINGKASAN PERFORMA dan RINCIAN PER SESI SHIFT KASIR (SUDAH TUTUP SESI).
     * - Kolom Catatan murni mengambil dari Catatan Tutup Sesi ($s['note']) dan mendukung multi-baris penuh agar teks tidak terpotong.
     */
    private function generateSalesReportPdfBinary(array $reportData): string
    {
        $sessions = $reportData['sessions'] ?? [];

        $pagesChunk = [];
        if (empty($sessions)) {
            $pagesChunk[] = [];
        } else {
            $pagesChunk[] = array_slice($sessions, 0, 12);
            $remaining    = array_slice($sessions, 12);
            if (!empty($remaining)) {
                foreach (array_chunk($remaining, 17) as $chunk) {
                    $pagesChunk[] = $chunk;
                }
            }
        }

        $objects    = [];
        $objects[1] = "<< /Type /Catalog /Pages 2 0 R >>";
        $objects[3] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>";
        $objects[4] = "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>";

        $pageObjIds = [];
        $nextObjId  = 5;
        $globalNo   = 1;
        $totalPages = count($pagesChunk);

        // Lebar 14 Kolom Lengkap (Total = 786pt di atas A4 Landscape 842x595, margin kiri-kanan 28pt)
        // Kolom Catatan diperlebar menjadi 112pt agar catatan tutup sesi yang panjang muat utuh tanpa terpotong
        $cols = [
            ['title' => 'No',               'w' => 20,  'align' => 'center'],
            ['title' => 'Kasir & Cabang',   'w' => 74,  'align' => 'left'],
            ['title' => 'Sesi Operasional', 'w' => 82,  'align' => 'center'],
            ['title' => 'Modal Awal',       'w' => 48,  'align' => 'right'],
            ['title' => 'Tunai',            'w' => 50,  'align' => 'right'],
            ['title' => 'QRIS',             'w' => 50,  'align' => 'right'],
            ['title' => 'Pendapatan',       'w' => 54,  'align' => 'right'],
            ['title' => 'Pengeluaran',      'w' => 48,  'align' => 'right'],
            ['title' => 'Laba Bersih',      'w' => 54,  'align' => 'right'],
            ['title' => 'Transaksi',        'w' => 40,  'align' => 'center'],
            ['title' => 'Kas Sistem',       'w' => 50,  'align' => 'right'],
            ['title' => 'Kas Aktual',       'w' => 50,  'align' => 'right'],
            ['title' => 'Selisih',          'w' => 54,  'align' => 'center'],
            ['title' => 'Catatan',          'w' => 112, 'align' => 'left'],
        ];

        $summaryCols = [
            ['title' => 'Modal Awal',        'w' => 106, 'val' => $reportData['total_opening_balance_fmt'] ?? 'Rp 0', 'color' => [0.12, 0.16, 0.22]],
            ['title' => 'Tunai',             'w' => 110, 'val' => $reportData['total_cash_sales_fmt'] ?? 'Rp 0',      'color' => [0.12, 0.16, 0.22]],
            ['title' => 'QRIS',              'w' => 110, 'val' => $reportData['total_qris_sales_fmt'] ?? 'Rp 0',      'color' => [0.01, 0.45, 0.78]],
            ['title' => 'Total Pendapatan',  'w' => 120, 'val' => $reportData['total_revenue_fmt'] ?? 'Rp 0',         'color' => [0.08, 0.10, 0.15]],
            ['title' => 'Total Pengeluaran', 'w' => 110, 'val' => $reportData['total_expenses_fmt'] ?? 'Rp 0',        'color' => [0.78, 0.15, 0.15]],
            ['title' => 'Laba Bersih',       'w' => 120, 'val' => $reportData['total_net_profit_fmt'] ?? 'Rp 0',      'color' => [0.09, 0.50, 0.22]],
            ['title' => 'Total Transaksi',   'w' => 110, 'val' => ($reportData['total_transactions'] ?? 0) . ' (' . ($reportData['total_items'] ?? 0) . ' Item)', 'color' => [0.12, 0.16, 0.22]],
        ];

        $printedAt = Carbon::now('Asia/Jakarta')->format('d/m/Y H:i') . ' WIB';

        foreach ($pagesChunk as $pageIdx => $pageSessions) {
            $pageObjId    = $nextObjId++;
            $contentObjId = $nextObjId++;
            $pageObjIds[] = "{$pageObjId} 0 R";

            $ops        = [];
            $leftMargin = 28.0;
            $tableWidth = 786.0;
            $y          = 562.0;

            if ($pageIdx === 0) {
                // Header Banner
                $ops[] = $this->pdfRect($leftMargin, $y - 26, $tableWidth, 26, [0.11, 0.16, 0.24], [0.11, 0.16, 0.24], 0.5);
                $ops[] = $this->pdfRect($leftMargin, $y - 26, 5, 26, [0.92, 0.35, 0.05], [0.92, 0.35, 0.05], 0.5);
                $ops[] = $this->pdfText($leftMargin + 14, $y - 17, "LAPORAN PENJUALAN & PENGELUARAN (SESI TUTUP KASIR)", 11.5, true, [1, 1, 1]);
                $y -= 26;

                // Box Info Periode & Filter Kasir (dengan margin bottom 16pt ke judul Ringkasan Performa)
                $metaH = 28.0;
                $ops[] = $this->pdfRect($leftMargin, $y - $metaH, $tableWidth, $metaH, [0.97, 0.98, 0.99], [0.80, 0.83, 0.87], 0.6);
                $ops[] = $this->pdfText($leftMargin + 10, $y - 11, "Periode      : " . ($reportData['period_label'] ?? '-'), 8.0, true, [0.15, 0.18, 0.22]);
                $ops[] = $this->pdfText($leftMargin + 10, $y - 22, "Filter Kasir : " . ($reportData['cashier_filter'] ?? 'Semua Kasir'), 8.0, true, [0.15, 0.18, 0.22]);
                $ops[] = $this->pdfText($leftMargin + 400, $y - 11, "Sesi Tutup  : " . ($reportData['total_sessions'] ?? 0) . " Sesi", 8.0, true, [0.15, 0.18, 0.22]);
                $ops[] = $this->pdfText($leftMargin + 400, $y - 22, "Waktu Cetak : " . $printedAt, 8.0, false, [0.32, 0.35, 0.40]);
                $y -= ($metaH + 16);

                // Judul RINGKASAN PERFORMA + Margin Bottom 9pt sebelum tabel ringkasan
                $ops[] = $this->pdfText($leftMargin, $y, "RINGKASAN PERFORMA", 8.5, true, [0.11, 0.16, 0.24]);
                $y -= 9;

                $sumHeadH = 16.0;
                $sumValH  = 20.0;
                $sx       = $leftMargin;

                foreach ($summaryCols as $sc) {
                    $ops[] = $this->pdfRect($sx, $y - $sumHeadH, $sc['w'], $sumHeadH, [0.92, 0.94, 0.97], [0.75, 0.79, 0.84], 0.5);
                    $ops[] = $this->pdfAlignedText($sx, $y - 11, $sc['w'], $sc['title'], 7.4, true, 'center', [0.15, 0.20, 0.28]);

                    $ops[] = $this->pdfRect($sx, $y - $sumHeadH - $sumValH, $sc['w'], $sumValH, [1.0, 1.0, 1.0], [0.75, 0.79, 0.84], 0.5);
                    $ops[] = $this->pdfAlignedText($sx, $y - $sumHeadH - 13, $sc['w'], $sc['val'], 8.2, true, 'center', $sc['color']);
                    $sx += $sc['w'];
                }

                // Margin bottom 18pt sesudah Tabel Ringkasan Performa menuju judul Rincian Sesi
                $y -= ($sumHeadH + $sumValH + 18);

                // Judul RINCIAN PER SESI SHIFT KASIR + Margin Bottom 9pt sebelum tabel utama
                $ops[] = $this->pdfText($leftMargin, $y, "RINCIAN PER SESI SHIFT KASIR (SUDAH TUTUP SESI)", 8.5, true, [0.11, 0.16, 0.24]);
                $y -= 9;
            } else {
                $y = 556.0;
            }

            // Header Tabel 14 Kolom
            $thH  = 20.0;
            $curX = $leftMargin;
            foreach ($cols as $col) {
                $ops[] = $this->pdfRect($curX, $y - $thH, $col['w'], $thH, [0.15, 0.21, 0.30], [0.15, 0.21, 0.30], 0.6);
                $ops[] = $this->pdfAlignedText($curX, $y - 13, $col['w'], $col['title'], 6.6, true, 'center', [1.0, 1.0, 1.0]);
                $curX += $col['w'];
            }
            $y -= $thH;

            if (empty($pageSessions)) {
                $emptyH = 26.0;
                $ops[]  = $this->pdfRect($leftMargin, $y - $emptyH, $tableWidth, $emptyH, [1, 1, 1], [0.78, 0.81, 0.85], 0.5);
                $ops[]  = $this->pdfAlignedText($leftMargin, $y - 16, $tableWidth, "Belum ada sesi kasir yang ditutup pada periode dan filter ini.", 8.2, false, 'center', [0.42, 0.45, 0.50]);
                $y -= $emptyH;
            } else {
                // Tinggi baris 28pt agar leluasa memuat hingga 3 baris catatan tutup sesi tanpa terpotong
                $rowH = 28.0;

                foreach ($pageSessions as $rIdx => $s) {
                    $rowBotY = $y - $rowH;
                    $bg      = ($rIdx % 2 === 0) ? [1.0, 1.0, 1.0] : [0.973, 0.980, 0.990];
                    $curX    = $leftMargin;

                    // Kolom Catatan MURNI diambil dari Catatan Tutup Sesi ($s['note']), BUKAN dari rincian pengeluaran
                    $rawNote   = trim((string) ($s['note'] ?? '-'));
                    $noteLines = $this->wrapTextIntoLines($rawNote !== '' ? $rawNote : '-', 34, 3);

                    $diffVal   = (int) ($s['difference'] ?? 0);
                    $diffColor = [0.09, 0.50, 0.22]; // Hijau (Sesuai)
                    if ($diffVal < 0) {
                        $diffColor = [0.78, 0.15, 0.15]; // Merah (Kurang)
                    } elseif ($diffVal > 0) {
                        $diffColor = [0.01, 0.45, 0.78]; // Biru (Lebih)
                    }

                    $cellsData = [
                        // 0. No
                        ['lines' => [(string) $globalNo++], 'bold' => [true], 'colors' => [[0.12, 0.15, 0.20]]],
                        // 1. Kasir & Cabang (2 Baris)
                        [
                            'lines'  => [
                                Str::limit($s['cashier_name'], 18, ''),
                                '(' . Str::limit($s['branch_name'], 16, '') . ')',
                            ],
                            'bold'   => [true, false],
                            'colors' => [[0.12, 0.15, 0.20], [0.35, 0.39, 0.45]],
                        ],
                        // 2. Sesi Operasional (2 Baris)
                        [
                            'lines'  => array_values(array_filter([$s['period_line_1'] ?? '-', $s['period_line_2'] ?? ''])),
                            'bold'   => [false, false],
                            'colors' => [[0.15, 0.18, 0.22], [0.28, 0.32, 0.38]],
                        ],
                        // 3. Modal Awal
                        ['lines' => [$s['opening_balance_fmt']], 'bold' => [false], 'colors' => [[0.12, 0.15, 0.20]]],
                        // 4. Tunai
                        ['lines' => [$s['cash_sales_fmt']], 'bold' => [false], 'colors' => [[0.12, 0.15, 0.20]]],
                        // 5. QRIS
                        ['lines' => [$s['qris_sales_fmt']], 'bold' => [false], 'colors' => [[0.01, 0.45, 0.78]]],
                        // 6. Pendapatan
                        ['lines' => [$s['total_revenue_fmt']], 'bold' => [true], 'colors' => [[0.08, 0.10, 0.15]]],
                        // 7. Pengeluaran
                        ['lines' => [$s['expenses_fmt']], 'bold' => [false], 'colors' => [[0.78, 0.15, 0.15]]],
                        // 8. Laba Bersih
                        ['lines' => [$s['net_profit_fmt']], 'bold' => [true], 'colors' => [[0.09, 0.50, 0.22]]],
                        // 9. Transaksi (2 Baris)
                        [
                            'lines'  => ["{$s['total_transactions']} Trx", "({$s['total_items']} item)"],
                            'bold'   => [true, false],
                            'colors' => [[0.12, 0.15, 0.20], [0.35, 0.39, 0.45]],
                        ],
                        // 10. Kas Sistem
                        ['lines' => [$s['expected_balance_fmt']], 'bold' => [false], 'colors' => [[0.12, 0.15, 0.20]]],
                        // 11. Kas Aktual
                        ['lines' => [$s['closing_balance_fmt']], 'bold' => [true], 'colors' => [[0.12, 0.15, 0.20]]],
                        // 12. Selisih (2 Baris: Status & Nominal)
                        [
                            'lines'  => [$s['difference_status'] ?? 'Sesuai', $s['difference_amount'] ?? '(Rp 0)'],
                            'bold'   => [true, false],
                            'colors' => [$diffColor, $diffColor],
                        ],
                        // 13. Catatan Tutup Sesi (1 s/d 3 Baris penuh tanpa terpotong)
                        [
                            'lines'  => $noteLines,
                            'bold'   => [false, false, false],
                            'colors' => [[0.22, 0.26, 0.32], [0.22, 0.26, 0.32], [0.22, 0.26, 0.32]],
                        ],
                    ];

                    foreach ($cols as $cIdx => $col) {
                        $ops[] = $this->pdfRect($curX, $rowBotY, $col['w'], $rowH, $bg, [0.80, 0.83, 0.87], 0.45);

                        $cellLines  = $cellsData[$cIdx]['lines'];
                        $cellBolds  = $cellsData[$cIdx]['bold'];
                        $cellColors = $cellsData[$cIdx]['colors'];
                        $lineCount  = count($cellLines);

                        if ($lineCount >= 3) {
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 19.5, $col['w'], $cellLines[0], 5.9, $cellBolds[0] ?? false, $col['align'], $cellColors[0] ?? [0.12, 0.15, 0.20]);
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 11.8, $col['w'], $cellLines[1], 5.9, $cellBolds[1] ?? false, $col['align'], $cellColors[1] ?? [0.12, 0.15, 0.20]);
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 4.2,  $col['w'], $cellLines[2], 5.9, $cellBolds[2] ?? false, $col['align'], $cellColors[2] ?? [0.12, 0.15, 0.20]);
                        } elseif ($lineCount === 2) {
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 16.2, $col['w'], $cellLines[0], 6.3, $cellBolds[0] ?? false, $col['align'], $cellColors[0] ?? [0.12, 0.15, 0.20]);
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 6.8,  $col['w'], $cellLines[1], 6.0, $cellBolds[1] ?? false, $col['align'], $cellColors[1] ?? [0.30, 0.34, 0.40]);
                        } else {
                            $ops[] = $this->pdfAlignedText($curX, $rowBotY + 11.5, $col['w'], $cellLines[0] ?? '-', 6.4, $cellBolds[0] ?? false, $col['align'], $cellColors[0] ?? [0.12, 0.15, 0.20]);
                        }

                        $curX += $col['w'];
                    }

                    $y = $rowBotY;
                }
            }

            $ops[] = $this->pdfAlignedText(
                $leftMargin,
                22.0,
                $tableWidth,
                "Halaman " . ($pageIdx + 1) . " dari " . $totalPages,
                8.0,
                true,
                'right',
                [0.35, 0.38, 0.43]
            );

            $streamData = implode("\n", $ops);
            $streamLen  = strlen($streamData);

            $objects[$pageObjId]    = "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 842 595] /Resources << /Font << /F1 3 0 R /F2 4 0 R >> >> /Contents {$contentObjId} 0 R >>";
            $objects[$contentObjId] = "<< /Length {$streamLen} >>\nstream\n{$streamData}\nendstream";
        }

        $kidsStr    = implode(' ', $pageObjIds);
        $objects[2] = "<< /Type /Pages /Kids [ {$kidsStr} ] /Count {$totalPages} >>";
        ksort($objects);

        $pdf     = "%PDF-1.4\n%\xE2\xE3\xCF\xD3\n";
        $offsets = [];

        foreach ($objects as $id => $body) {
            $offsets[$id] = strlen($pdf);
            $pdf .= "{$id} 0 obj\n{$body}\nendobj\n";
        }

        $xrefOffset = strlen($pdf);
        $totalObjs  = count($objects) + 1;
        $pdf .= "xref\n0 {$totalObjs}\n";
        $pdf .= "0000000000 65535 f \n";

        for ($i = 1; $i < $totalObjs; $i++) {
            $pdf .= sprintf("%010d 00000 n \n", $offsets[$i] ?? 0);
        }

        $pdf .= "trailer\n<< /Size {$totalObjs} /Root 1 0 R >>\nstartxref\n{$xrefOffset}\n%%EOF";

        return $pdf;
    }

    /**
     * Membungkus teks catatan tutup sesi menjadi maksimal $maxLines baris tanpa memotong kata
     */
    private function wrapTextIntoLines(string $text, int $maxCharsPerLine = 34, int $maxLines = 3): array
    {
        $clean = trim(preg_replace('/\s+/', ' ', $text));
        if ($clean === '' || $clean === '-') {
            return ['-'];
        }
        if (strlen($clean) <= $maxCharsPerLine) {
            return [$clean];
        }

        $wrapped = wordwrap($clean, $maxCharsPerLine, "\n", true);
        $parts   = array_values(array_filter(array_map('trim', explode("\n", $wrapped)), fn($v) => $v !== ''));

        if (count($parts) <= $maxLines) {
            return $parts;
        }

        $result = array_slice($parts, 0, $maxLines - 1);
        $rest   = implode(' ', array_slice($parts, $maxLines - 1));
        $result[] = $rest;

        return $result;
    }

    /**
     * Mendukung format tanggal custom baik DENGAN SPASI (01/09/2026 - 01/11/2026)
     * maupun TANPA SPASI (01/09/2026-01/11/2026) sesuai aturan format DD/MM/YYYY.
     */
    private function validateCustomDateRangeString(string $rawInput): array
    {
        $clean = str_replace('_', ' ', trim($rawInput));

        if (!preg_match('/(\d{2})\/(\d{2})\/(\d{4})\s*-\s*(\d{2})\/(\d{2})\/(\d{4})/', $clean, $m)) {
            return [
                'error' => "⚠️ *FORMAT TANGGAL CUSTOM TIDAK SESUAI*\n\n"
                    . "Format tanggal yang Anda masukkan (*{$clean}*) tidak sesuai dengan format sistem POS.\n\n"
                    . "Harap masukkan dengan format:\n*DD/MM/YYYY - DD/MM/YYYY* atau *DD/MM/YYYY-DD/MM/YYYY*\n_(Contoh: 01/09/2026 - 01/11/2026)_",
            ];
        }

        [$full, $d1, $m1, $y1, $d2, $m2, $y2] = $m;

        if (!checkdate((int) $m1, (int) $d1, (int) $y1) || !checkdate((int) $m2, (int) $d2, (int) $y2)) {
            return [
                'error' => "⚠️ *TANGGAL TIDAK VALID*\n\n"
                    . "Tanggal yang Anda masukkan (*{$clean}*) tidak ada di kalender. Harap periksa kembali tanggal dan bulannya.",
            ];
        }

        $start = Carbon::createFromDate((int) $y1, (int) $m1, (int) $d1, 'Asia/Jakarta')->startOfDay();
        $end   = Carbon::createFromDate((int) $y2, (int) $m2, (int) $d2, 'Asia/Jakarta')->endOfDay();

        if ($start->gt($end)) {
            $startStr = "{$d1}/{$m1}/{$y1}";
            $endStr   = "{$d2}/{$m2}/{$y2}";
            return [
                'error' => "⚠️ *RENTANG TANGGAL TERBALIK / TIDAK SESUAI*\n\n"
                    . "Tanggal mulai (*{$startStr}*) tidak boleh lebih besar/akhir dari tanggal selesai (*{$endStr}*).\n\n"
                    . "Silakan ketik kembali dari tanggal awal ke tanggal akhir dengan format:\n*DD/MM/YYYY - DD/MM/YYYY*\n"
                    . "_(Contoh yang benar: {$endStr} - {$startStr})_",
            ];
        }

        return [
            'start'      => $start,
            'end'        => $end,
            'normalized' => "{$d1}/{$m1}/{$y1} - {$d2}/{$m2}/{$y2}",
            'label'      => "Custom ({$d1}/{$m1}/{$y1} - {$d2}/{$m2}/{$y2})",
        ];
    }

    private function cleanOwnerMessage($rawMsg): string
    {
        $decoded = trim(urldecode((string) ($rawMsg ?? '')));
        if ($decoded === '' || in_array(strtolower($decoded), ['undefined', 'null', '[object object]'])) {
            $decoded = trim((string) Cache::get('wa_last_owner_message', ''));
        }
        return $decoded;
    }

    private function normalizePeriodInput(
        string $rawPeriod,
        string $customDate,
        string $ownerMsg,
        string $fallbackPeriod = 'today',
        string $fallbackCustom = '',
        bool $hasPendingPeriod = false
    ): array {
        $cleanPeriod = strtolower(str_replace('_', ' ', trim(urldecode($rawPeriod))));
        $cleanCustom = str_replace('_', ' ', trim(urldecode($customDate)));
        $cleanMsg    = trim($ownerMsg);
        $lowerMsg    = strtolower($cleanMsg);

        if (in_array(strtoupper($cleanCustom), ['AUTO', 'NONE', 'NULL', '-', 'TIDAK ADA', 'UNDEFINED', ''])) {
            $cleanCustom = '';
        }

        if (preg_match('/\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}\s*(?:-|s\/d|sampai|to)\s*\d{1,4}[\/\-]\d{1,2}[\/\-]\d{1,4}/i', $cleanMsg)) {
            $val = $this->validateCustomDateRangeString($cleanMsg);
            if (isset($val['error'])) {
                return ['error' => $val['error']];
            }
            return ['period' => 'custom', 'custom_date' => $val['normalized']];
        }

        if ($hasPendingPeriod && in_array($fallbackPeriod, ['today', '7_days', '30_days', 'custom'])) {
            if ($fallbackPeriod === 'custom' && $fallbackCustom !== '') {
                return ['period' => 'custom', 'custom_date' => $fallbackCustom];
            }
            if ($fallbackPeriod !== 'custom') {
                return ['period' => $fallbackPeriod, 'custom_date' => ''];
            }
        }

        if ($cleanCustom !== '' && preg_match('/\d/', $cleanCustom)) {
            $val = $this->validateCustomDateRangeString($cleanCustom);
            if (isset($val['error'])) {
                return ['error' => $val['error']];
            }
            return ['period' => 'custom', 'custom_date' => $val['normalized']];
        }

        if (str_contains($cleanPeriod, '30') || str_contains($cleanPeriod, 'bulan') || str_contains($cleanPeriod, 'month') || $cleanPeriod === '3') {
            return ['period' => '30_days', 'custom_date' => ''];
        }
        if (str_contains($cleanPeriod, '7') || str_contains($cleanPeriod, 'minggu') || str_contains($cleanPeriod, 'week') || $cleanPeriod === '2') {
            return ['period' => '7_days', 'custom_date' => ''];
        }
        if (str_contains($cleanPeriod, 'today') || str_contains($cleanPeriod, 'hari ini') || str_contains($cleanPeriod, 'harian') || $cleanPeriod === '1') {
            return ['period' => 'today', 'custom_date' => ''];
        }
        if ($cleanPeriod === 'custom' && $fallbackCustom !== '') {
            return ['period' => 'custom', 'custom_date' => $fallbackCustom];
        }

        if (str_contains($lowerMsg, '30 hari') || str_contains($lowerMsg, 'sebulan')) {
            return ['period' => '30_days', 'custom_date' => ''];
        }
        if (str_contains($lowerMsg, '7 hari') || str_contains($lowerMsg, 'seminggu')) {
            return ['period' => '7_days', 'custom_date' => ''];
        }
        if (str_contains($lowerMsg, 'hari ini')) {
            return ['period' => 'today', 'custom_date' => ''];
        }

        if (!empty($fallbackPeriod) && in_array($fallbackPeriod, ['30_days', '7_days', 'custom', 'today'])) {
            return [
                'period'      => $fallbackPeriod,
                'custom_date' => $fallbackPeriod === 'custom' ? $fallbackCustom : '',
            ];
        }

        return ['period' => 'today', 'custom_date' => ''];
    }

    private function normalizeCashierInput(string $cashierIn, string $ownerMsg): string
    {
        $cleanIn  = trim(str_replace('_', ' ', urldecode($cashierIn)));
        $cleanMsg = trim($ownerMsg);

        if ($cleanMsg !== '') {
            $lowerMsg = strtolower($cleanMsg);
            if ($lowerMsg === '1' || in_array($lowerMsg, ['semua', 'semua kasir', 'all'])) {
                return 'all';
            }

            if (preg_match('/^([2-9]|\d{2,})$/', $lowerMsg)) {
                $matched = $this->resolveCashierUser($lowerMsg);
                if ($matched) {
                    return (string) $matched->name;
                }
            }

            if (!preg_match('/(hari|custom|\d{2}\/\d{2}\/\d{4})/i', $lowerMsg)) {
                $matched = $this->resolveCashierUser($cleanMsg);
                if ($matched) {
                    return (string) $matched->name;
                }
            }
        }

        if ($cleanIn === '' || in_array(strtolower($cleanIn), ['all', 'semua', 'semua kasir', 'auto', '0', '1', 'undefined'])) {
            return 'all';
        }

        $matchedFromIn = $this->resolveCashierUser($cleanIn);
        if ($matchedFromIn) {
            return (string) $matchedFromIn->name;
        }

        return 'all';
    }

    private function resolveCashierUser(string $input): ?User
    {
        $clean = trim(str_replace('_', ' ', $input));
        if ($clean === '' || in_array(strtolower($clean), ['all', 'semua', 'semua kasir', 'auto', '0', '1'])) {
            return null;
        }

        $allCashiers = User::role('cashier')
            ->where('is_active', true)
            ->orderBy('id', 'asc')
            ->get()
            ->values();

        if (preg_match('/^(?:nomor\s+|no\s+|opsi\s+)?(\d+)$/i', $clean, $mNum)) {
            $num = (int) $mNum[1];
            if ($num === 1) {
                return null;
            }
            if ($num >= 2 && isset($allCashiers[$num - 2])) {
                return $allCashiers[$num - 2];
            }
        }

        $sortedByLen = $allCashiers->sortByDesc(fn($u) => strlen($u->name))->values();

        foreach ($sortedByLen as $c) {
            if (strtolower(trim($c->name)) === strtolower($clean)) {
                return $c;
            }
        }

        foreach ($sortedByLen as $c) {
            $bName = trim((string) $c->branch_name);
            if (
                stripos($c->name, $clean) !== false ||
                stripos($clean, $c->name) !== false ||
                ($bName !== '' && (stripos($bName, $clean) !== false || stripos($clean, $bName) !== false))
            ) {
                return $c;
            }
        }

        return null;
    }

    private function findExactOrBestProduct(string $searchName): ?Product
    {
        $cleanSearch = strtolower(trim(preg_replace('/\s+/', ' ', $searchName)));
        if ($cleanSearch === '') {
            return null;
        }

        $products = Product::where('is_active', true)
            ->with(['stock', 'category'])
            ->get()
            ->sortByDesc(fn($p) => strlen(trim($p->name)))
            ->values();

        foreach ($products as $prod) {
            if (strtolower(trim($prod->name)) === $cleanSearch) {
                return $prod;
            }
        }

        foreach ($products as $prod) {
            $pLower = strtolower(trim($prod->name));
            if (str_contains($cleanSearch, $pLower) || str_contains($pLower, $cleanSearch)) {
                return $prod;
            }
        }

        return null;
    }

    private function resolvePeriodDates(string $period, string $customDate): array
    {
        $now = Carbon::now('Asia/Jakarta');

        if ($period === '7_days') {
            $start = $now->copy()->subDays(6)->startOfDay();
            $end   = $now->copy()->endOfDay();
            return [
                'start' => $start,
                'end'   => $end,
                'label' => '7 Hari Terakhir (' . $start->format('d/m/Y') . ' - ' . $end->format('d/m/Y') . ')',
            ];
        }

        if ($period === '30_days') {
            $start = $now->copy()->subDays(29)->startOfDay();
            $end   = $now->copy()->endOfDay();
            return [
                'start' => $start,
                'end'   => $end,
                'label' => '30 Hari Terakhir (' . $start->format('d/m/Y') . ' - ' . $end->format('d/m/Y') . ')',
            ];
        }

        if ($period === 'custom' || ($customDate !== '' && preg_match('/\d/', $customDate))) {
            $val = $this->validateCustomDateRangeString($customDate);
            if (isset($val['error'])) {
                return ['error' => $val['error']];
            }
            return [
                'start' => $val['start'],
                'end'   => $val['end'],
                'label' => $val['label'],
            ];
        }

        $start = $now->copy()->startOfDay();
        $end   = $now->copy()->endOfDay();
        return [
            'start' => $start,
            'end'   => $end,
            'label' => 'Hari Ini (' . $start->format('d/m/Y') . ')',
        ];
    }

    private function pdfRect(float $x, float $y, float $w, float $h, array $fillRgb, array $strokeRgb, float $lineWidth = 0.5): string
    {
        return sprintf(
            "q %.2f w %.3f %.3f %.3f rg %.3f %.3f %.3f RG %.2f %.2f %.2f %.2f re B Q",
            $lineWidth,
            $fillRgb[0], $fillRgb[1], $fillRgb[2],
            $strokeRgb[0], $strokeRgb[1], $strokeRgb[2],
            $x, $y, $w, $h
        );
    }

    private function pdfText(float $x, float $y, string $text, float $fontSize = 8.0, bool $bold = false, array $rgb = [0, 0, 0]): string
    {
        $font  = $bold ? '/F2' : '/F1';
        $clean = preg_replace('/[^\x20-\x7E]/', '', $text);
        $clean = str_replace(['\\', '(', ')'], ['\\\\', '\\(', '\\)'], $clean);

        return sprintf(
            "BT %s %.1f Tf %.3f %.3f %.3f rg %.2f %.2f Td (%s) Tj ET",
            $font, $fontSize, $rgb[0], $rgb[1], $rgb[2], $x, $y, $clean
        );
    }

    private function pdfAlignedText(float $cellX, float $y, float $cellW, string $text, float $fontSize, bool $bold, string $align, array $rgb): string
    {
        $clean   = preg_replace('/[^\x20-\x7E]/', '', $text);
        $estW    = strlen($clean) * ($fontSize * 0.49);
        $padding = 3.5;

        if ($align === 'center') {
            $tx = $cellX + max($padding, ($cellW - $estW) / 2);
        } elseif ($align === 'right') {
            $tx = $cellX + max($padding, $cellW - $estW - $padding);
        } else {
            $tx = $cellX + $padding;
        }

        return $this->pdfText($tx, $y, $clean, $fontSize, $bold, $rgb);
    }

    /**
     * Generator Excel (.xlsx) — TIDAK DIUBAH
     */
    private function buildSalesReportXlsxBinary(array $reportData, array $sessions): string
    {
        $rows = [
            ["LAPORAN PENJUALAN & PENGELUARAN (SESI TUTUP KASIR)"],
            ["Periode", $reportData['period_label'] ?? '-'],
            ["Filter Kasir", $reportData['cashier_filter'] ?? 'Semua Kasir'],
            ["Sesi Tutup", ($reportData['total_sessions'] ?? 0) . " Sesi"],
            ["Waktu Cetak", Carbon::now('Asia/Jakarta')->format('d/m/Y H:i') . " WIB"],
            [],
            ["RINGKASAN PERFORMA"],
            ["Modal Awal (Rp)", $reportData['total_opening_balance'] ?? 0],
            ["Tunai (Rp)", $reportData['total_cash_sales'] ?? 0],
            ["QRIS (Rp)", $reportData['total_qris_sales'] ?? 0],
            ["Total Pendapatan (Rp)", $reportData['total_revenue'] ?? 0],
            ["Total Pengeluaran (Rp)", $reportData['total_expenses'] ?? 0],
            ["Laba Bersih (Rp)", $reportData['total_net_profit'] ?? 0],
            ["Total Transaksi", ($reportData['total_transactions'] ?? 0) . " (" . ($reportData['total_items'] ?? 0) . " Item)"],
            [],
            [
                "No",
                "Nama Kasir",
                "Cabang",
                "Sesi Operasional",
                "Modal Awal (Rp)",
                "Tunai (Rp)",
                "QRIS (Rp)",
                "Pendapatan (Rp)",
                "Pengeluaran (Rp)",
                "Rincian Pengeluaran",
                "Laba Bersih (Rp)",
                "Transaksi",
                "Kas Sistem (Rp)",
                "Kas Aktual (Rp)",
                "Selisih Kas",
                "Catatan Tutup Sesi",
            ],
        ];

        foreach ($sessions as $idx => $s) {
            $expSummary = collect($s['expense_details'] ?? [])
                ->map(fn($e) => "{$e['description']} ({$e['amount_fmt']})")
                ->implode('; ');

            $rows[] = [
                $idx + 1,
                $s['cashier_name'],
                $s['branch_name'],
                $s['session_period'],
                $s['opening_balance'],
                $s['cash_sales'],
                $s['qris_sales'],
                $s['total_revenue'],
                $s['expenses'],
                $expSummary ?: '-',
                $s['net_profit'],
                "{$s['total_transactions']} ({$s['total_items']} item)",
                $s['expected_balance'],
                $s['closing_balance'],
                $s['difference_label'],
                $s['note'],
            ];
        }

        return $this->buildNativeXlsxBinary($rows, 'Laporan Sesi Kasir');
    }

    private function buildNativeXlsxBinary(array $rows, string $sheetName = 'Laporan'): string
    {
        if (!class_exists(\ZipArchive::class)) {
            $handle = fopen('php://temp', 'r+');
            foreach ($rows as $r) {
                fputcsv($handle, $r);
            }
            rewind($handle);
            $csv = "\xEF\xBB\xBF" . stream_get_contents($handle);
            fclose($handle);
            return $csv;
        }

        $tmpFile = tempnam(sys_get_temp_dir(), 'xlsx_');
        $zip     = new \ZipArchive();
        $zip->open($tmpFile, \ZipArchive::CREATE | \ZipArchive::OVERWRITE);

        $zip->addFromString('[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
  <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
  <Default Extension="xml" ContentType="application/xml"/>
  <Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>
  <Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>
</Types>');

        $zip->addFromString('_rels/.rels', '<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/>
</Relationships>');

        $safeSheet = htmlspecialchars(substr($sheetName, 0, 31), ENT_XML1);
        $zip->addFromString('xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8"?>
<workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships">
  <sheets><sheet name="' . $safeSheet . '" sheetId="1" r:id="rId1"/></sheets>
</workbook>');

        $zip->addFromString('xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
  <Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/>
</Relationships>');

        $sheetXml = '<?xml version="1.0" encoding="UTF-8"?>
<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
<cols>
  <col min="1" max="1" width="6" customWidth="1"/>
  <col min="2" max="3" width="20" customWidth="1"/>
  <col min="4" max="4" width="32" customWidth="1"/>
  <col min="5" max="16" width="18" customWidth="1"/>
</cols>
<sheetData>';

        foreach ($rows as $rIdx => $row) {
            $rowNum = $rIdx + 1;
            $sheetXml .= '<row r="' . $rowNum . '">';
            foreach (array_values($row) as $cIdx => $val) {
                $colLetter = $this->excelColLetter($cIdx);
                $cellRef   = $colLetter . $rowNum;
                if (is_int($val) || is_float($val)) {
                    $sheetXml .= '<c r="' . $cellRef . '" t="n"><v>' . $val . '</v></c>';
                } else {
                    $escapedVal = htmlspecialchars((string) $val, ENT_XML1);
                    $sheetXml .= '<c r="' . $cellRef . '" t="inlineStr"><is><t>' . $escapedVal . '</t></is></c>';
                }
            }
            $sheetXml .= '</row>';
        }

        $sheetXml .= '</sheetData></worksheet>';
        $zip->addFromString('xl/worksheets/sheet1.xml', $sheetXml);
        $zip->close();

        $binary = file_get_contents($tmpFile);
        @unlink($tmpFile);

        return $binary ?: '';
    }

    private function excelColLetter(int $index): string
    {
        $letter = '';
        while ($index >= 0) {
            $letter = chr(($index % 26) + 65) . $letter;
            $index  = intdiv($index, 26) - 1;
        }
        return $letter;
    }

    private function getPublicBaseUrl(Request $request): string
    {
        $host = $request->getHttpHost();
        if (str_contains($host, 'ngrok')) {
            return "https://{$host}";
        }
        return rtrim($request->getSchemeAndHttpHost(), '/');
    }

    private function sendFonnteMessage(string $phone, string $message): array
    {
        $token = trim((string) env('FONNTE_TOKEN', ''));
        try {
            $res = Http::withoutVerifying()
                ->timeout(15)
                ->withHeaders(['Authorization' => $token])
                ->post('https://api.fonnte.com/send', [
                    'target'  => $phone,
                    'message' => $message,
                ]);
            return $res->json() ?? ['raw' => $res->body()];
        } catch (\Exception $e) {
            Log::error('Fonnte Message Error: ' . $e->getMessage());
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
}