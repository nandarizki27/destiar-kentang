import 'dart:math' as math;
import 'dart:ui' as ui;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/dashboard_overview.dart';

class CashierBarChart extends StatefulWidget {
  const CashierBarChart({super.key, required this.data});

  final List<DashboardCashierStat> data;

  @override
  State<CashierBarChart> createState() => _CashierBarChartState();
}

class _CashierBarChartState extends State<CashierBarChart> {
  // Indeks bar yang sedang di-tap/klik: (cashierIndex, barType: 0=Pendapatan, 1=Pengeluaran, 2=Laba)
  int? _selectedCashierIdx;
  int? _selectedBarType;

  @override
  Widget build(BuildContext context) {
    if (widget.data.isEmpty) {
      return const SizedBox(
        height: 260,
        child: Center(
          child: Text(
            'Belum ada sesi kasir yang ditutup hari ini.',
            style: TextStyle(color: Colors.grey, fontSize: 13),
          ),
        ),
      );
    }

    final maxVal = widget.data.fold<int>(
      0,
      (prev, e) => math.max(
        prev,
        math.max(e.revenue, math.max(e.expenses, (e.revenue - e.expenses))),
      ),
    );
    final safeMax = maxVal <= 0 ? 500000 : (maxVal * 1.18).ceil();

    return Column(
      children: [
        // Legend 3 Kategori (Pendapatan, Pengeluaran, Laba Bersih)
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 16,
          runSpacing: 8,
          children: [
            _legendItem(const Color(0xFF2196F3), 'Pendapatan (Tunai + QRIS)'),
            _legendItem(const Color(0xFFE64A19), 'Pengeluaran'),
            _legendItem(const Color(0xFF2E7D32), 'Laba Bersih'),
          ],
        ),
        const SizedBox(height: 14),

        // Area Diagram Interaktif
        SizedBox(
          height: 260,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) => _handleInteraction(details.localPosition, constraints.biggest, safeMax),
                child: CustomPaint(
                  size: Size(constraints.maxWidth, 260),
                  painter: _Cashier3BarPainter(
                    data: widget.data,
                    maxVal: safeMax,
                    selectedCashierIdx: _selectedCashierIdx,
                    selectedBarType: _selectedBarType,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Ketuk batang grafik untuk melihat rincian nominal',
          style: TextStyle(fontSize: 11, color: Colors.grey[500], fontStyle: FontStyle.italic),
        ),
      ],
    );
  }

  void _handleInteraction(Offset pos, Size size, int maxVal) {
    const leftPadding = 64.0;
    const bottomPadding = 30.0;
    final chartWidth = size.width - leftPadding;

    if (pos.dx < leftPadding || pos.dx > size.width || pos.dy > size.height - bottomPadding) {
      setState(() {
        _selectedCashierIdx = null;
        _selectedBarType = null;
      });
      return;
    }

    final groupCount = widget.data.length;
    final groupWidth = chartWidth / groupCount;
    final clickedGroupIdx = ((pos.dx - leftPadding) / groupWidth).floor().clamp(0, groupCount - 1);

    final groupCenterX = leftPadding + (groupWidth * clickedGroupIdx) + (groupWidth / 2);
    final barWidth = math.min(18.0, groupWidth * 0.18);
    const spacing = 4.0;

    // Batang 0: Pendapatan (Kiri)
    final b0Left = groupCenterX - (barWidth * 1.5) - spacing;
    final b0Right = b0Left + barWidth;

    // Batang 1: Pengeluaran (Tengah)
    final b1Left = groupCenterX - (barWidth / 2);
    final b1Right = b1Left + barWidth;

    // Batang 2: Laba Bersih (Kanan)
    final b2Left = groupCenterX + (barWidth / 2) + spacing;
    final b2Right = b2Left + barWidth;

    int? detectedType;
    if (pos.dx >= b0Left - 4 && pos.dx <= b0Right + 4) {
      detectedType = 0;
    } else if (pos.dx >= b1Left - 4 && pos.dx <= b1Right + 4) {
      detectedType = 1;
    } else if (pos.dx >= b2Left - 4 && pos.dx <= b2Right + 4) {
      detectedType = 2;
    } else {
      // Jika diklik area dalam grup kasir tersebut
      detectedType = 0;
    }

    setState(() {
      if (_selectedCashierIdx == clickedGroupIdx && _selectedBarType == detectedType) {
        // Toggle tutup jika di-tap ulang
        _selectedCashierIdx = null;
        _selectedBarType = null;
      } else {
        _selectedCashierIdx = clickedGroupIdx;
        _selectedBarType = detectedType;
      }
    });
  }

  Widget _legendItem(Color color, String label) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 10,
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
        ),
        const SizedBox(width: 6),
        Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500)),
      ],
    );
  }
}

class _Cashier3BarPainter extends CustomPainter {
  _Cashier3BarPainter({
    required this.data,
    required this.maxVal,
    required this.selectedCashierIdx,
    required this.selectedBarType,
  });

  final List<DashboardCashierStat> data;
  final int maxVal;
  final int? selectedCashierIdx;
  final int? selectedBarType;

  static final _currencyFmt = NumberFormat.compactCurrency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);

  @override
  void paint(Canvas canvas, Size size) {
    const leftPadding = 64.0;
    const bottomPadding = 30.0;
    final chartWidth = size.width - leftPadding;
    final chartHeight = size.height - bottomPadding;

    final gridPaint = Paint()
      ..color = Colors.grey.shade200
      ..strokeWidth = 1;

    // Garis Grid Horizontal & Label Y
    const gridLines = 4;
    final textStyle = TextStyle(color: Colors.grey[500], fontSize: 10);
    for (var i = 0; i <= gridLines; i++) {
      final y = chartHeight - (chartHeight / gridLines) * i;
      canvas.drawLine(Offset(leftPadding, y), Offset(size.width, y), gridPaint);

      final val = (maxVal / gridLines) * i;
      final label = i == 0 ? 'Rp0' : _currencyFmt.format(val);
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: leftPadding - 6);
      tp.paint(canvas, Offset(leftPadding - tp.width - 6, y - tp.height / 2));
    }

    final groupCount = data.length;
    final groupWidth = chartWidth / groupCount;
    final barWidth = math.min(18.0, groupWidth * 0.18);
    const spacing = 4.0;

    final revPaint = Paint()..color = const Color(0xFF2196F3);
    final expPaint = Paint()..color = const Color(0xFFE64A19);
    final netPaint = Paint()..color = const Color(0xFF2E7D32);

    Rect? activeTooltipRect;
    String activeTooltipText = '';

    for (var i = 0; i < groupCount; i++) {
      final item = data[i];
      final netProfit = math.max(0, item.revenue - item.expenses);
      final groupCenterX = leftPadding + (groupWidth * i) + (groupWidth / 2);

      // 1. Batang Pendapatan (Kiri)
      final revHeight = (item.revenue / maxVal) * chartHeight;
      final b0Left = groupCenterX - (barWidth * 1.5) - spacing;
      final revRect = Rect.fromLTWH(b0Left, chartHeight - revHeight, barWidth, revHeight);
      canvas.drawRRect(RRect.fromRectAndRadius(revRect, const Radius.circular(3)), revPaint);

      // 2. Batang Pengeluaran (Tengah)
      final expHeight = (item.expenses / maxVal) * chartHeight;
      final b1Left = groupCenterX - (barWidth / 2);
      final expRect = Rect.fromLTWH(b1Left, chartHeight - expHeight, barWidth, expHeight);
      canvas.drawRRect(RRect.fromRectAndRadius(expRect, const Radius.circular(3)), expPaint);

      // 3. Batang Laba Bersih (Kanan)
      final netHeight = (netProfit / maxVal) * chartHeight;
      final b2Left = groupCenterX + (barWidth / 2) + spacing;
      final netRect = Rect.fromLTWH(b2Left, chartHeight - netHeight, barWidth, netHeight);
      canvas.drawRRect(RRect.fromRectAndRadius(netRect, const Radius.circular(3)), netPaint);

      // Cek apakah item ini sedang aktif dipilih
      if (selectedCashierIdx == i) {
        if (selectedBarType == 0) {
          activeTooltipRect = revRect;
          activeTooltipText = 'Pendapatan: ${CurrencyFormatter.format(item.revenue)}';
        } else if (selectedBarType == 1) {
          activeTooltipRect = expRect;
          activeTooltipText = 'Pengeluaran: ${CurrencyFormatter.format(item.expenses)}';
        } else if (selectedBarType == 2) {
          activeTooltipRect = netRect;
          activeTooltipText = 'Laba Bersih: ${CurrencyFormatter.format(netProfit)}';
        }
      }

      // Label Nama Kasir di Bawah
      final nameTp = TextPainter(
        text: TextSpan(
          text: item.cashierName,
          style: TextStyle(
            color: selectedCashierIdx == i ? Colors.black87 : Colors.grey[600],
            fontSize: 11,
            fontWeight: selectedCashierIdx == i ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: groupWidth);
      nameTp.paint(canvas, Offset(groupCenterX - nameTp.width / 2, chartHeight + 8));
    }

    // Gambar Tooltip Badge jika ada batang yang diklik
    if (activeTooltipRect != null) {
      final tipTp = TextPainter(
        text: TextSpan(
          text: activeTooltipText,
          style: const TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.bold),
        ),
        textDirection: ui.TextDirection.ltr,
      )..layout();

      const tipPaddingH = 8.0;
      const tipPaddingV = 4.0;
      final tipWidth = tipTp.width + (tipPaddingH * 2);
      final tipHeight = tipTp.height + (tipPaddingV * 2);

      var tipX = activeTooltipRect.center.dx - (tipWidth / 2);
      tipX = tipX.clamp(leftPadding, size.width - tipWidth);
      final tipY = math.max(4.0, activeTooltipRect.top - tipHeight - 6);

      final bgRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(tipX, tipY, tipWidth, tipHeight),
        const Radius.circular(6),
      );

      final shadowPaint = Paint()
        ..color = Colors.black.withOpacity(0.2)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4);
      canvas.drawRRect(bgRect.shift(const Offset(0, 2)), shadowPaint);

      final tipBgPaint = Paint()..color = const Color(0xFF263238);
      canvas.drawRRect(bgRect, tipBgPaint);

      tipTp.paint(canvas, Offset(tipX + tipPaddingH, tipY + tipPaddingV));
    }
  }

  @override
  bool shouldRepaint(_Cashier3BarPainter old) =>
      old.data != data ||
      old.maxVal != maxVal ||
      old.selectedCashierIdx != selectedCashierIdx ||
      old.selectedBarType != selectedBarType;
}