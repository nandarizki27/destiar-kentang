import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/utils/currency_formatter.dart';
import '../../domain/entities/product.dart';

class ProductCard extends StatelessWidget {
  const ProductCard({
    super.key,
    required this.product,
    required this.quantityInCart,
    required this.onAdd,
    required this.onRemove,
    this.hasPromo = false,
    this.promoLabel,
  });

  final Product product;
  final int quantityInCart;
  final VoidCallback onAdd;
  final VoidCallback onRemove;
  final bool hasPromo;
  final String? promoLabel;

  @override
  Widget build(BuildContext context) {
    final isOut = product.isOutOfStock;
    final isSelected = quantityInCart > 0;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.03),
            blurRadius: 4,
            offset: const Offset(0, 1.5),
          ),
        ],
      ),
      foregroundDecoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? const Color(0xFFE65100) : Colors.grey.shade200,
          width: isSelected ? 1.5 : 1, // Ketebalan border kembali ramping
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Opacity(
        opacity: isOut ? 0.5 : 1,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: (product.imageUrl != null && product.imageUrl!.trim().isNotEmpty)
                        ? Image.network(
                            product.imageUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => _placeholderImage(),
                          )
                        : _placeholderImage(),
                  ),
                  if (product.isLowStock && !isOut)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _badge('Stok menipis', AppTheme.warningColor),
                    ),
                  if (isOut)
                    Positioned(
                      top: 6,
                      left: 6,
                      child: _badge('Habis', AppTheme.errorColor),
                    ),
                  if (hasPromo)
                    Positioned(
                      top: 6,
                      right: 6,
                      child: _badge(promoLabel ?? 'Promo', AppTheme.successColor),
                    ),
                ],
              ),
            ),
            Padding(
              // Padding kembali ramping (horizontal 10, vertical 6-8)
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.name,
                    maxLines: 1, // Kunci 1 baris agar tidak mendorong tinggi kartu
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    CurrencyFormatter.format(product.price),
                    style: const TextStyle(
                      color: Color(0xFFE65100),
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _quantityControl(isOut),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _quantityControl(bool isOut) {
    if (isOut) {
      return const SizedBox(
        height: 28,
        child: Center(
          child: Text('Stok habis', style: TextStyle(fontSize: 10.5, color: Colors.grey)),
        ),
      );
    }

    if (quantityInCart == 0) {
      return SizedBox(
        height: 28, // Tinggi kembali ringkas
        width: double.infinity,
        child: OutlinedButton(
          onPressed: onAdd,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            side: const BorderSide(color: Color(0xFFE65100), width: 1),
            shape: const StadiumBorder(),
            backgroundColor: Colors.transparent,
          ),
          child: const Icon(Icons.add, size: 17, color: Color(0xFFE65100)),
        ),
      );
    }

    return SizedBox(
      height: 28, // Stepper ramping
      child: Row(
        children: [
          _stepperButton(icon: Icons.remove, onTap: onRemove),
          Expanded(
            child: Text(
              '$quantityInCart',
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
            ),
          ),
          _stepperButton(icon: Icons.add, onTap: onAdd),
        ],
      ),
    );
  }

  Widget _stepperButton({required IconData icon, required VoidCallback onTap}) {
    return SizedBox(
      width: 28,
      height: 28,
      child: Material(
        color: const Color(0xFFE65100),
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          borderRadius: BorderRadius.circular(6),
          onTap: onTap,
          child: Icon(icon, size: 14, color: Colors.white),
        ),
      ),
    );
  }

  Widget _placeholderImage() {
    return Container(
      color: Colors.grey.shade100,
      child: Icon(Icons.fastfood_rounded, size: 30, color: Colors.grey.shade400),
    );
  }

  Widget _badge(String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(4)),
      child: Text(
        text,
        style: const TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.w600),
      ),
    );
  }
}