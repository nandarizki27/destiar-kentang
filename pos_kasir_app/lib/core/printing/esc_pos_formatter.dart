import 'dart:typed_data';
import '../utils/currency_formatter.dart';
import '../../features/order/domain/entities/order.dart';

/// ESC/POS formatter untuk printer thermal 58mm (32 char/baris).
/// Menggunakan font reguler (tidak tebal) dan word wrapping rapi untuk alamat.
class EscPosFormatter {
  EscPosFormatter._();

  static const int _esc = 0x1B;
  static const int _gs  = 0x1D;
  static const int _lf  = 0x0A;
  static const int _cols = 32;

  /// Struk lengkap untuk pembeli (tanpa tebal / normal weight).
  static Uint8List customerReceipt(OrderEntity order) {
    final b = _Buf();
    b.add(_esc); b.add(0x40); // ESC @ init printer

    // 1. Header Brand Mitra & Cabang
    final storeName = order.store?.name.isNotEmpty == true
        ? order.store!.name
        : 'VECTRA POS';
    _center(b, storeName.toUpperCase());

    if (order.store?.branchName.isNotEmpty ?? false) {
      _center(b, order.store!.branchName);
    }
    if (order.store?.address.isNotEmpty ?? false) {
      _centerWordWrapped(b, order.store!.address);
    }
    if (order.store?.phone.isNotEmpty ?? false) {
      _center(b, 'Telp: ${order.store!.phone}');
    }
    _div(b, '=');

    // 2. Nomor Antrian (Besar, tanpa bold)
    _center(b, 'NO. ANTRIAN:');
    _centerBig(b, '${order.queueNumber ?? '-'}');
    _div(b, '-');

    // 3. Metadata Transaksi (Menggunakan waktu bayar jika ada, fallback ke createdAt)
    final transactionTime = order.paidAt ?? order.createdAt;
    _two(b, 'No. Inv', order.orderNumber);
    _two(b, 'Waktu', _fmtDate(transactionTime));
    _two(b, 'Kasir', order.cashier?.name ?? 'Kasir');
    _div(b, '-');

    // 4. Rincian Item Produk (Word wrapped rapi)
    for (final item in order.items) {
      _leftWordWrapped(b, item.productName);

      final leftPart = '  ${item.quantity}x @${CurrencyFormatter.format(item.price)}';
      final rightPart = CurrencyFormatter.format(item.subtotal);
      _two(b, leftPart, rightPart);
    }
    _div(b, '-');

    // 5. Perhitungan Subtotal, Diskon, Total
    _two(b, 'Subtotal', CurrencyFormatter.format(order.subtotal));
    if (order.discount > 0) {
      final discLabel = 'Diskon${order.promotionName != null ? ' (${order.promotionName})' : ''}';
      _two(b, discLabel, '-${CurrencyFormatter.format(order.discount)}');
    }
    _div(b, '=');
    _two(b, 'TOTAL', CurrencyFormatter.format(order.total));
    _div(b, '=');

    // 6. Metode Pembayaran & Kembalian
    if (order.isCash) {
      _two(b, 'Pembayaran', 'Tunai');
      _two(b, 'Bayar', CurrencyFormatter.format(order.paidAmount ?? order.total));
      _two(b, 'Kembalian', CurrencyFormatter.format(order.changeAmount ?? 0));
    } else {
      _two(b, 'Pembayaran', 'QRIS');
      _two(b, 'Status', 'LUNAS');
    }

    _div(b, '-');

    // 7. Footer Struk
    _center(b, 'TERIMA KASIH');
    _center(b, 'Simpan struk ini sebagai');
    _center(b, 'bukti pembayaran yang sah');

    // Feed baris & potong kertas
    b.add(_lf); b.add(_lf); b.add(_lf);
    b.add(_gs); b.add(0x56); b.add(0x42); b.add(0x00);
    return b.bytes;
  }

  /// Tiket dapur — ringkas untuk bagian produksi makanan/minuman (tanpa tebal).
  static Uint8List kitchenTicket(OrderEntity order) {
    final b = _Buf();
    b.add(_esc); b.add(0x40);

    _center(b, '*** ORDER DAPUR ***');
    _div(b, '=');

    _center(b, 'ANTRIAN:');
    _centerBig(b, '${order.queueNumber ?? '-'}');
    _div(b, '-');

    final transactionTime = order.paidAt ?? order.createdAt;
    _two(b, 'Inv', order.orderNumber);
    _two(b, 'Waktu', _fmtDate(transactionTime));
    _two(b, 'Kasir', order.cashier?.name ?? 'Kasir');
    _div(b, '-');

    for (final item in order.items) {
      _leftWordWrapped(b, '${item.quantity}x ${item.productName}');
    }

    _div(b, '=');
    _center(b, '[HARAP SEGERA DIPROSES]');

    b.add(_lf); b.add(_lf); b.add(_lf);
    b.add(_gs); b.add(0x56); b.add(0x42); b.add(0x00);
    return b.bytes;
  }

  /// Format cetak untuk pengetesan koneksi printer (Test Print)
  static Uint8List testReceipt({
    required int printerNumber,
    required String storeName,
    required String branchName,
  }) {
    final b = _Buf();
    b.add(_esc); b.add(0x40);

    _center(b, '-- TES CETAK - PRINTER $printerNumber --');
    _center(b, 'Printer terhubung!');

    final storeBranchInfo = branchName.isNotEmpty
        ? '$storeName - $branchName'
        : storeName;
    _centerWordWrapped(b, storeBranchInfo);

    b.add(_lf); b.add(_lf); b.add(_lf);
    b.add(_gs); b.add(0x56); b.add(0x42); b.add(0x00);
    return b.bytes;
  }

  /// Laporan Penutupan Sesi Kasir (Z-Report / Closing Session) - Tanpa cetak tebal
  static Uint8List closeSessionReceipt({
    required String storeName,
    required String branchName,
    required String cashierName,
    required String openedAt,
    required String closedAt,
    required int openingBalance,
    required int cashSales,
    required int qrisSales,
    required int totalExpenses,
    required int expectedBalance,
    required int actualBalance,
    required int difference,
    String? note,
  }) {
    final b = _Buf();
    b.add(_esc); b.add(0x40); // ESC @ init printer

    // 1. Header
    final headerStore = branchName.isNotEmpty ? '$storeName - $branchName' : storeName;
    _center(b, headerStore.toUpperCase());
    _center(b, 'LAPORAN TUTUP SESI KASIR');
    _div(b, '=');

    // 2. Info Kasir & Waktu
    _two(b, 'Kasir', cashierName);
    _two(b, 'Buka', openedAt);
    _two(b, 'Tutup', closedAt);
    _div(b, '-');

    // 3. Arus Kas (Menggunakan istilah Pendapatan Tunai & Pendapatan QRIS)
    _two(b, 'Modal Awal', CurrencyFormatter.format(openingBalance));
    _two(b, 'Pendapatan Tunai', CurrencyFormatter.format(cashSales));
    _two(b, 'Pendapatan QRIS', CurrencyFormatter.format(qrisSales));
    _two(b, 'Pengeluaran Kas', '- ${CurrencyFormatter.format(totalExpenses)}');
    _div(b, '=');

    // 4. Rekonsiliasi Kas
    _two(b, 'Kas Seharusnya', CurrencyFormatter.format(expectedBalance));
    _two(b, 'Kas Fisik Aktual', CurrencyFormatter.format(actualBalance));
    _div(b, '-');

    final isDeficit = expectedBalance < 0;
    String diffText = 'Pas (Rp 0)';
    if (difference > 0) {
      diffText = 'Lebih +${CurrencyFormatter.format(difference)}';
    } else if (difference < 0) {
      diffText = isDeficit
          ? 'Talangan -${CurrencyFormatter.format(difference.abs())}'
          : 'Kurang -${CurrencyFormatter.format(difference.abs())}';
    }
    _two(b, isDeficit && difference < 0 ? 'Status Defisit' : 'Selisih', diffText);

    if (note != null && note.isNotEmpty) {
      _div(b, '-');
      _leftWordWrapped(b, 'Catatan: $note');
    }

    _div(b, '=');
    _center(b, 'TERIMA KASIH');

    // Feed baris & potong kertas
    b.add(_lf); b.add(_lf); b.add(_lf);
    b.add(_gs); b.add(0x56); b.add(0x42); b.add(0x00);
    return b.bytes;
  }

  // ── Helper Formatter & Perintah ESC/POS ─────────────────────────────────────

  static void _left(_Buf b, String t) {
    b.addAll(_enc(t));
    b.add(_lf);
  }

  static void _center(_Buf b, String t) {
    b.add(_esc); b.add(0x61); b.add(0x01); // Justify Center
    b.addAll(_enc(t));
    b.add(_lf);
    b.add(_esc); b.add(0x61); b.add(0x00); // Reset Left
  }

  static void _centerBig(_Buf b, String t) {
    b.add(_esc); b.add(0x61); b.add(0x01); // Center
    b.add(_gs);  b.add(0x21); b.add(0x11); // Double width & double height
    b.addAll(_enc(t));
    b.add(_lf);
    b.add(_gs);  b.add(0x21); b.add(0x00); // Reset Font Size
    b.add(_esc); b.add(0x61); b.add(0x00); // Reset Left
  }

  /// Membungkus baris berdasarkan kata (Word Wrap) agar tidak terpotong di tengah kata
  static List<String> _wrapWords(String text, int width) {
    final words = text.split(' ');
    final List<String> lines = [];
    String currentLine = '';

    for (final word in words) {
      if (word.isEmpty) continue;
      if (currentLine.isEmpty) {
        currentLine = word;
      } else if (currentLine.length + 1 + word.length <= width) {
        currentLine += ' $word';
      } else {
        lines.add(currentLine);
        currentLine = word;
      }
    }

    if (currentLine.isNotEmpty) {
      lines.add(currentLine);
    }
    return lines;
  }

  static void _centerWordWrapped(_Buf b, String t) {
    final lines = _wrapWords(t, _cols);
    for (final line in lines) {
      _center(b, line);
    }
  }

  static void _leftWordWrapped(_Buf b, String t) {
    final lines = _wrapWords(t, _cols);
    for (final line in lines) {
      _left(b, line);
    }
  }

  static void _div(_Buf b, String c) {
    _left(b, c * _cols);
  }

  static void _two(_Buf b, String l, String r) {
    final total = _cols;
    String line;
    if (l.length + r.length >= total) {
      final maxL = total - r.length - 1;
      final safeL = maxL > 0 ? l.substring(0, maxL) : l;
      line = '$safeL $r';
    } else {
      line = '$l${' ' * (total - l.length - r.length)}$r';
    }
    _left(b, line);
  }

  static List<int> _enc(String t) =>
      t.codeUnits.map((c) => c > 0xFF ? 0x3F : c).toList();

  static String _fmtDate(DateTime? dt) {
    if (dt == null) return '-';
    final d = dt.toLocal();
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    final year = d.year;
    final hour = d.hour.toString().padLeft(2, '0');
    final min = d.minute.toString().padLeft(2, '0');
    return '$day/$month/$year $hour:$min';
  }
}

class _Buf {
  final List<int> _d = [];
  void add(int b) => _d.add(b);
  void addAll(List<int> bs) => _d.addAll(bs);
  Uint8List get bytes => Uint8List.fromList(_d);
}