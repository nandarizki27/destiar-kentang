import 'dart:typed_data';
import 'package:excel/excel.dart' as xl;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/report_entities.dart';

class ReportExportHelper {
  /// 1. Cetak Laporan Lengkap (PDF)
  static Future<void> exportFullReportPdf({
    required ReportData data,
    required String dateRangeTitle,
  }) async {
    final pdf = pw.Document();

    final df = DateFormat('dd MMM yyyy');
    final periodText = '${df.format(data.dateFrom)} s/d ${df.format(data.dateTo)}';

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => [
          // Header Dokumen
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    'LAPORAN PENJUALAN & KASIR',
                    style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
                  ),
                  pw.SizedBox(height: 4),
                  pw.Text('VECTRA Point Of Sale', style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 11)),
                  pw.Text('Periode: $periodText ($dateRangeTitle)', style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 11)),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Waktu Unduh:', style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey600)),
                  pw.Text(
                    DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()),
                    style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold),
                  ),
                ],
              ),
            ],
          ),
          pw.Divider(thickness: 1, color: PdfColors.grey300),
          pw.SizedBox(height: 12),

          // Ringkasan Finansial
          pw.Text('Ringkasan Finansial', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.Row(
            children: [
              _metricBox('Total Pendapatan', CurrencyFormatter.format(data.summary.totalRevenue)),
              pw.SizedBox(width: 8),
              _metricBox('Total Modal Awal', CurrencyFormatter.format(data.summary.totalOpeningBalance)),
              pw.SizedBox(width: 8),
              _metricBox('Total Pengeluaran', CurrencyFormatter.format(data.summary.totalExpenses)),
              pw.SizedBox(width: 8),
              _metricBox('Total Transaksi', '${data.summary.totalTransactions} (${data.summary.totalItemsSold} item)'),
            ],
          ),
          pw.SizedBox(height: 20),

          // Tabel Sesi Kasir
          pw.Text('Daftar Performa Sesi Kasir', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            cellAlignment: pw.Alignment.centerLeft,
            headers: [
              'Kasir',
              'Sesi Operasional',
              'Modal Awal',
              'Pendapatan Tunai',
              'Pendapatan QRIS',
              'Total Pendapatan',
              'Pengeluaran',
              'Laba Bersih',
              'Transaksi',
            ],
            data: data.byCashier.map((c) {
              return [
                c.cashierName,
                c.shiftName.replaceAll('\n', ' '),
                CurrencyFormatter.format(c.openingBalance),
                CurrencyFormatter.format(c.cashSales),
                CurrencyFormatter.format(c.qrisSales),
                CurrencyFormatter.format(c.totalRevenue),
                CurrencyFormatter.format(c.expenses),
                CurrencyFormatter.format(c.netProfit),
                '${c.totalTransactions}',
              ];
            }).toList(),
          ),
          pw.SizedBox(height: 20),

          // 5 Produk Terlaris
          pw.Text('5 Produk Terlaris Periode Ini', style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 8),
          pw.TableHelper.fromTextArray(
            headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
            headers: ['No', 'Nama Produk', 'Jumlah Terjual', 'Total Omzet'],
            data: data.topProducts.take(5).map((p) {
              return [
                '${p.rank}',
                p.productName,
                '${p.totalQuantity} item',
                CurrencyFormatter.format(p.totalRevenue),
              ];
            }).toList(),
          ),
        ],
      ),
    );

    final cleanTitle = dateRangeTitle.replaceAll(' ', '_').toLowerCase();
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'Laporan_POS_$cleanTitle.pdf',
    );
  }

  /// 2. Unduh PDF Khusus Detail Sesi Kasir (Dengan Kas Seharusnya & Selisih)
  static Future<void> exportCashierSessionPdf(CashierPerformance cashier) async {
    final pdf = pw.Document();

    final expectedCash = cashier.openingBalance + cashier.cashSales - cashier.expenses;
    final cashDifference = cashier.finalCashBalance - expectedCash;

    String diffLabel = 'Pas (Rp 0)';
    if (cashDifference > 0) {
      diffLabel = 'Lebih (+${CurrencyFormatter.format(cashDifference)})';
    } else if (cashDifference < 0) {
      diffLabel = 'Kurang (-${CurrencyFormatter.format(cashDifference.abs())})';
    }

    pdf.addPage(
      pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(32),
        build: (context) => pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            // Header
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: [
                pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text('REKONSILIASI KAS & SESI SHIFT', style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold)),
                    pw.SizedBox(height: 4),
                    pw.Text('Kasir: ${cashier.cashierName}', style: const pw.TextStyle(fontSize: 12)),
                    pw.Text('Sesi: ${cashier.shiftName.replaceAll('\n', ' • ')}', style: const pw.TextStyle(color: PdfColors.grey700, fontSize: 10)),
                  ],
                ),
                pw.Text(
                  DateFormat('dd/MM/yyyy HH:mm').format(DateTime.now()),
                  style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600),
                ),
              ],
            ),
            pw.Divider(thickness: 1, color: PdfColors.grey300),
            pw.SizedBox(height: 12),

            // Ringkasan Rekonsiliasi Kas (8 Kotak 4 Baris x 2 Kolom)
            pw.Text('Ringkasan Rekonsiliasi Kas', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _metricBox('Modal Awal', CurrencyFormatter.format(cashier.openingBalance)),
                pw.SizedBox(width: 8),
                _metricBox('Pendapatan Tunai', CurrencyFormatter.format(cashier.cashSales)),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _metricBox('Pendapatan QRIS', CurrencyFormatter.format(cashier.qrisSales)),
                pw.SizedBox(width: 8),
                _metricBox('Total Pengeluaran', CurrencyFormatter.format(cashier.expenses)),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _metricBox('Kas Seharusnya (Sistem)', CurrencyFormatter.format(expectedCash)),
                pw.SizedBox(width: 8),
                _metricBox('Total Kas Fisik Aktual', CurrencyFormatter.format(cashier.finalCashBalance)),
              ],
            ),
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _metricBox('Selisih Kas', diffLabel),
                pw.SizedBox(width: 8),
                _metricBox('Laba Bersih', CurrencyFormatter.format(cashier.netProfit)),
              ],
            ),
            pw.SizedBox(height: 18),

            // Rincian Pengeluaran Kas Kecil
            pw.Text('Rincian Pengeluaran Kas Kecil', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            if (cashier.expenseItems.isEmpty)
              pw.Text('Tidak ada pengeluaran pada sesi ini.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600))
            else
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
                headers: ['Keterangan Pengeluaran', 'Jumlah Nominal'],
                data: cashier.expenseItems.map((e) => [e.title, CurrencyFormatter.format(e.amount)]).toList(),
              ),
            pw.SizedBox(height: 18),

            // Produk Terlaris Kasir Ini
            pw.Text('Produk Terlaris Sesi Ini', style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 6),
            if (cashier.cashierTopProducts.isEmpty)
              pw.Text('Belum ada transaksi produk.', style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey600))
            else
              pw.TableHelper.fromTextArray(
                headerStyle: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 9),
                cellStyle: const pw.TextStyle(fontSize: 9),
                headerDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
                headers: ['No', 'Nama Produk', 'Jumlah', 'Total Penjualan'],
                data: cashier.cashierTopProducts.map((p) => [
                  '${p.rank}',
                  p.productName,
                  '${p.totalQuantity} item',
                  CurrencyFormatter.format(p.totalRevenue),
                ]).toList(),
              ),
          ],
        ),
      ),
    );

    final cleanName = cashier.cashierName.replaceAll(' ', '_');
    await Printing.sharePdf(
      bytes: await pdf.save(),
      filename: 'Detail_Shift_$cleanName.pdf',
    );
  }

  /// 3. Ekspor Data ke Excel (.xlsx) (Dilengkapi Kolom Kas Seharusnya & Selisih)
  static Future<void> exportToExcel({
    required ReportData data,
    required String dateRangeTitle,
  }) async {
    final excel = xl.Excel.createExcel();
    final sheet = excel['Performa Kasir'];
    excel.setDefaultSheet('Performa Kasir');

    // Header Kolom Excel
    final headers = [
      'Kasir',
      'Sesi Operasional',
      'Modal Awal',
      'Pendapatan Tunai',
      'Pendapatan QRIS',
      'Total Pendapatan',
      'Pengeluaran',
      'Laba Bersih',
      'Kas Seharusnya',
      'Total Kas Fisik Aktual',
      'Selisih Kas',
      'Total Transaksi',
    ];

    sheet.appendRow(headers.map((h) => xl.TextCellValue(h)).toList());

    // Isi Baris Data
    for (final c in data.byCashier) {
      final expectedCash = c.openingBalance + c.cashSales - c.expenses;
      final cashDifference = c.finalCashBalance - expectedCash;

      sheet.appendRow([
        xl.TextCellValue(c.cashierName),
        xl.TextCellValue(c.shiftName.replaceAll('\n', ' ')),
        xl.IntCellValue(c.openingBalance),
        xl.IntCellValue(c.cashSales),
        xl.IntCellValue(c.qrisSales),
        xl.IntCellValue(c.totalRevenue),
        xl.IntCellValue(c.expenses),
        xl.IntCellValue(c.netProfit),
        xl.IntCellValue(expectedCash),
        xl.IntCellValue(c.finalCashBalance),
        xl.IntCellValue(cashDifference),
        xl.IntCellValue(c.totalTransactions),
      ]);
    }

    final bytes = excel.save();
    if (bytes != null) {
      final cleanTitle = dateRangeTitle.replaceAll(' ', '_').toLowerCase();
      await Printing.sharePdf(
        bytes: Uint8List.fromList(bytes),
        filename: 'Laporan_POS_$cleanTitle.xlsx',
      );
    }
  }

  static pw.Widget _metricBox(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey300),
          borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(label, style: const pw.TextStyle(fontSize: 8.5, color: PdfColors.grey700)),
            pw.SizedBox(height: 3),
            pw.Text(value, style: pw.TextStyle(fontSize: 10.5, fontWeight: pw.FontWeight.bold)),
          ],
        ),
      ),
    );
  }
}