import 'dart:convert';

import 'package:flutter/material.dart';

import '../core/app_theme.dart';
import '../main.dart';
import '../models/models.dart';
import '../screens/product_screen.dart';

class NovaLogo extends StatelessWidget {
  const NovaLogo({super.key, this.compact = false});
  final bool compact;

  @override
  Widget build(BuildContext context) => Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Image.memory(_pasalhoEmblem, width: compact ? 34 : 40, height: compact ? 34 : 40, fit: BoxFit.contain, semanticLabel: 'PASALHO emblem'),
          const SizedBox(width: 8),
          const Text('PASALHO', style: TextStyle(color: AppColors.brand, fontWeight: FontWeight.w900, letterSpacing: .4)),
        ],
      );
}

class StoreSelector extends StatelessWidget {
  const StoreSelector({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Choose your store',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w900,
                        )),
                const SizedBox(height: 10),
                ...state.stores.map(
                  (store) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(store.name,
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(
                        [
                          if (store.temporarilyClosed) 'TEMPORARILY CLOSED',
                          if (store.address != null) store.address!,
                        ].join(' · '),
                        style: TextStyle(
                            color: store.temporarilyClosed
                                ? AppColors.danger
                                : null)),
                    leading: Icon(
                      state.selectedStore?.id == store.id
                          ? Icons.check_circle
                          : Icons.circle_outlined,
                      color: AppColors.brand,
                    ),
                    onTap: store.temporarilyClosed
                        ? null
                        : () async {
                            await state.selectStore(store);
                            if (sheetContext.mounted) {
                              Navigator.pop(sheetContext);
                            }
                          },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.location_on_outlined, size: 19),
            const SizedBox(width: 3),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 120),
              child: Text(
                state.selectedStore?.name ?? 'Choose store',
                overflow: TextOverflow.ellipsis,
                style:
                    const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
              ),
            ),
            const Icon(Icons.expand_more, size: 18),
          ],
        ),
      ),
    );
  }
}

class SectionHeading extends StatelessWidget {
  const SectionHeading({
    super.key,
    required this.title,
    this.eyebrow,
    this.action,
  });
  final String title;
  final String? eyebrow;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (eyebrow != null)
                  Text(
                    eyebrow!.toUpperCase(),
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontSize: 10,
                      letterSpacing: 1.5,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                const SizedBox(height: 4),
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        letterSpacing: -.7,
                      ),
                ),
              ],
            ),
          ),
          if (action != null) action!,
        ],
      );
}

class ProductCard extends StatelessWidget {
  const ProductCard({super.key, required this.product});
  final Product product;

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute<void>(
            builder: (_) => ProductScreen(product: product),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ProductImage(url: product.imageUrl),
                  if (product.discountPercent > 0)
                    Positioned(
                      left: 8,
                      top: 8,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: const Color(0xFFB2382B),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 4,
                          ),
                          child: Text(
                            'Save ${product.discountPercent}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(11),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    product.brand.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.muted,
                      fontSize: 9,
                      letterSpacing: .7,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    product.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      height: 1.2,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 7),
                  Text(
                    formatNpr(product.price),
                    style: const TextStyle(
                      color: AppColors.brand,
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    width: double.infinity,
                    height: 39,
                    child: ElevatedButton.icon(
                      onPressed: product.isAvailable
                          ? () {
                              state.addToCart(product);
                              ScaffoldMessenger.of(context)
                                ..hideCurrentSnackBar()
                                ..showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('${product.name} added to cart'),
                                    duration: const Duration(seconds: 1),
                                  ),
                                );
                            }
                          : null,
                      icon: const Icon(Icons.add, size: 17),
                      label: Text(product.isAvailable ? 'Add' : 'Unavailable'),
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size(0, 39),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ProductImage extends StatelessWidget {
  const ProductImage({super.key, required this.url, this.fit = BoxFit.cover});
  final String url;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    if (url.isEmpty || url.startsWith('/')) {
      return const ColoredBox(
        color: AppColors.cream,
        child: Center(
          child: Icon(Icons.inventory_2_outlined,
              color: AppColors.muted, size: 42),
        ),
      );
    }
    return Image.network(
      url,
      fit: fit,
      cacheWidth: (MediaQuery.sizeOf(context).width *
              MediaQuery.devicePixelRatioOf(context))
          .clamp(240, 1200)
          .round(),
      errorBuilder: (_, __, ___) => const ColoredBox(
        color: AppColors.cream,
        child: Center(
          child: Icon(Icons.inventory_2_outlined,
              color: AppColors.muted, size: 42),
        ),
      ),
      loadingBuilder: (context, child, progress) => progress == null
          ? child
          : const ColoredBox(
              color: AppColors.cream,
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            ),
    );
  }
}

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 58, color: AppColors.brand),
              const SizedBox(height: 16),
              Text(
                title,
                textAlign: TextAlign.center,
                style: Theme.of(context)
                    .textTheme
                    .titleLarge
                    ?.copyWith(fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, height: 1.5),
              ),
              if (action != null) ...[const SizedBox(height: 20), action!],
            ],
          ),
        ),
      );
}

final _pasalhoEmblem = base64Decode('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');
