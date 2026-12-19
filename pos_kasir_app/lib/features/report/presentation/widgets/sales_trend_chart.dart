import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/report_entities.dart';

class SalesTrendChart extends StatelessWidget {
  const SalesTrendChart({super.key, required this.data});

  final List<SalesTrendPoint> data;

  @override
  Widget build(BuildContext context) {
    if (data.isEmpty) {
      return const SizedBox(
        height: 220,
        child: Center(child: Text('Tidak ada data tren untuk periode ini.', style: TextStyle(color: Colors.grey))),
      );
    }

    final maxRevenue = data.map((e) => e.totalRevenue).fold<int>(0, (a, b) => a > b ? a : b);
    // Skala atas minimum diset ke Rp 500.000 agar tidak menghasilkan skala aneh seperti Rp 1
    final safeMax = maxRevenue <= 0 ? 500000 : (maxRevenue * 1.15).ceil();

    return SizedBox(
      height: 220,
      child: Padding(
        padding: const EdgeInsets.only(top: 8, right: 8),
        child: CustomPaint(
          painter: _TrendChartPainter(data: data, maxRevenue: safeMax),
          child: Container(),
        ),
      ),
    );
  }
}

class _TrendChartPainter extends CustomPainter {
  _TrendChartPainter({required this.data, required this.maxRevenue});

  final List<SalesTrendPoint> data;
  final int maxRevenue;

  static final _dateFmt = DateFormat('dd/MM');
  static final _currencyFmt = NumberFormat.compactCurrency(locale: 'id_ID', symbol: 'Rp', decimalDigits: 0);

  @override
  void paint(Canvas canvas, Size size) {
    const leftPadding = 56.0;
    const bottomPadding = 28.0;
    final chartWidth = size.width - leftPadding;
    final chartHeight = size.height - bottomPadding;

    final gridPaint = Paint()
      ..color = Colors.grey.shade100
      ..strokeWidth = 1;

    final linePaint = Paint()
      ..color = const Color(0xFFE65100)
      ..strokeWidth = 2.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final dotPaint = Paint()
      ..color = const Color(0xFFE65100)
      ..style = PaintingStyle.fill;

    // Grid Y
    const gridLines = 4;
    final textStyle = TextStyle(color: Colors.grey[400], fontSize: 10);
    for (var i = 0; i <= gridLines; i++) {
      final y = chartHeight - (chartHeight / gridLines) * i;
      canvas.drawLine(Offset(leftPadding, y), Offset(size.width, y), gridPaint);

      final value = (maxRevenue / gridLines) * i;
      final label = i == 0 ? 'Rp0' : _currencyFmt.format(value);
      final tp = TextPainter(
        text: TextSpan(text: label, style: textStyle),
        textDirection: ui.TextDirection.ltr,
      )..layout(maxWidth: leftPadding - 4);
      tp.paint(canvas, Offset(leftPadding - tp.width - 6, y - tp.height / 2));
    }

    final points = <Offset>[];
    for (var i = 0; i < data.length; i++) {
      final x = leftPadding + (chartWidth / (data.length <= 1 ? 1 : data.length - 1)) * i;
      final y = chartHeight - (data[i].totalRevenue / maxRevenue) * chartHeight;
      points.add(Offset(x, y.clamp(0.0, chartHeight)));
    }

    if (points.isNotEmpty) {
      final linePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 0; i < points.length - 1; i++) {
        final p0 = points[i];
        final p1 = points[i + 1];
        final controlX = (p0.dx + p1.dx) / 2;
        linePath.cubicTo(controlX, p0.dy, controlX, p1.dy, p1.dx, p1.dy);
      }

      final fillPath = Path.from(linePath)
        ..lineTo(points.last.dx, chartHeight)
        ..lineTo(points.first.dx, chartHeight)
        ..close();

      final fillPaint = Paint()
        ..shader = ui.Gradient.linear(
          Offset(0, 0),
          Offset(0, chartHeight),
          [
            const Color(0xFFE65100).withOpacity(0.18),
            const Color(0xFFE65100).withOpacity(0.01),
          ],
        )
        ..style = PaintingStyle.fill;

      canvas.drawPath(fillPath, fillPaint);
      canvas.drawPath(linePath, linePaint);

      for (var i = 0; i < points.length; i++) {
        canvas.drawCircle(points[i], 3.5, dotPaint);
        canvas.drawCircle(points[i], 3.5, Paint()..color = Colors.white..style = PaintingStyle.stroke..strokeWidth = 1.5);

        final showLabel = i == 0 || i == points.length - 1;
        if (showLabel) {
          final tp = TextPainter(
            text: TextSpan(text: _dateFmt.format(data[i].date), style: textStyle),
            textDirection: ui.TextDirection.ltr,
          )..layout();
          tp.paint(canvas, Offset(points[i].dx - tp.width / 2, chartHeight + 8));
        }
      }
    }
  }

  @override
  bool shouldRepaint(_TrendChartPainter old) => old.data != data;
}