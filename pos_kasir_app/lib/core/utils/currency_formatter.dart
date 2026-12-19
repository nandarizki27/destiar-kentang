import 'package:intl/intl.dart';

/// Format angka jadi "Rp10.000" - konsisten di seluruh app, satu tempat
/// kalau nanti mau ubah format (misal tambah desimal atau ganti simbol).
class CurrencyFormatter {
  CurrencyFormatter._();

  static final _formatter = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp',
    decimalDigits: 0,
  );

  static String format(int amount) => _formatter.format(amount);
}
