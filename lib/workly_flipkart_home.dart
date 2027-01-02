import 'package:flutter/material.dart';
import 'workly_theme.dart';

/// Flipkart-inspired customer storefront, adapted to Workly Mart's green identity.
/// Product data and all commerce actions remain owned by the existing app.
class WorklyFlipkartHome extends StatelessWidget {
  const WorklyFlipkartHome({
    super.key,
    required this.products,
    required this.categories,
    required this.loading,
    required this.showSkeleton,
    required this.loadError,
    required this.query,
    required this.onRefresh,
    required this.onSearchTap,
    required this.onWishlistTap,
    required this.onCartTap,
    required this.onViewCategories,
    required this.onProductTap,
    required this.onAdd,
    required this.onCategoryTap,
  });

  final List<dynamic> products;
  final List<Map<String, dynamic>> categories;
  final bool loading;
  final bool showSkeleton;
  final String? loadError;
  final String query;
  final Future<void> Function() onRefresh;
  final VoidCallback onSearchTap;
  final VoidCallback onWishlistTap;
  final VoidCallback onCartTap;
  final VoidCallback onViewCategories;
  final ValueChanged<dynamic> onProductTap;
  final ValueChanged<dynamic> onAdd;
  final ValueChanged<String> onCategoryTap;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              color: colors.surface,
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 12),
              child: Row(
                children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: WorklyColors.brand.withValues(alpha: .09),
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: const Icon(Icons.shopping_bag_rounded,
                        color: WorklyColors.brand, size: 25),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Workly Mart',
                            style: TextStyle(
                              color: colors.onSurface,
                              fontSize: 19,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.45,
                            )),
                        Text('Shop smart. Live better.',
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            )),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: onWishlistTap,
                    tooltip: 'Wishlist',
                    icon: const Icon(Icons.favorite_border_rounded),
                  ),
                  IconButton(
                    onPressed: onCartTap,
                    tooltip: 'Cart',
                    icon: const Icon(Icons.shopping_cart_outlined),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
              child: Material(
                color: colors.surface,
                borderRadius: BorderRadius.circular(14),
                child: InkWell(
                  onTap: onSearchTap,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    height: 50,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.search_rounded,
                            color: colors.onSurfaceVariant, size: 23),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Search for products, brands and more',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: colors.onSurfaceVariant,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        Icon(Icons.mic_none_rounded,
                            color: colors.onSurfaceVariant, size: 20),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 2),
              child: Container(
                height: 164,
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(19),
                  gradient: const LinearGradient(
                    colors: [Color(0xFF0D5134), Color(0xFF218653)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Stack(
                  children: [
                    Positioned(
                      right: -22,
                      top: -30,
                      child: Container(
                        width: 170,
                        height: 170,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: const Color(0x33D7F36A), width: 24),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 12,
                      bottom: 5,
                      child: Icon(Icons.local_mall_rounded,
                          size: 108,
                          color: const Color(0x33D7F36A)),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 17, 16, 14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 5),
                            decoration: BoxDecoration(
                              color: WorklyColors.accent,
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: const Text(
                              'WORKLY MART SPECIALS',
                              style: TextStyle(
                                color: Color(0xFF17351F),
                                fontSize: 9,
                                fontWeight: FontWeight.w900,
                                letterSpacing: .65,
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Everyday shopping.\nEveryday value.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 23,
                              height: 1.08,
                              fontWeight: FontWeight.w900,
                              letterSpacing: -.45,
                            ),
                          ),
                          const SizedBox(height: 7),
                          const Text(
                            'Discover something good today',
                            style: TextStyle(
                                color: Color(0xFFDCEBE0), fontSize: 11),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 12, 11),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Shop by category',
                        style: TextStyle(
                            fontSize: 17, fontWeight: FontWeight.w900)),
                  ),
                  TextButton(
                    onPressed: onViewCategories,
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 104,
              child: categories.isEmpty
                  ? Center(
                      child: Text('Categories coming soon',
                          style: TextStyle(color: colors.onSurfaceVariant)))
                  : ListView.separated(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      scrollDirection: Axis.horizontal,
                      itemCount: categories.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 13),
                      itemBuilder: (context, index) {
                        final category =
                            categories[index]['name']?.toString() ?? 'Shop';
                        final image =
                            categories[index]['image_url']?.toString() ?? '';
                        return InkWell(
                          onTap: () => onCategoryTap(category),
                          borderRadius: BorderRadius.circular(13),
                          child: SizedBox(
                            width: 72,
                            child: Column(
                              children: [
                                Container(
                                  width: 64,
                                  height: 64,
                                  decoration: BoxDecoration(
                                    color: colors.surface,
                                    borderRadius: BorderRadius.circular(15),
                                    border: Border.all(
                                        color: colors.outlineVariant),
                                  ),
                                  clipBehavior: Clip.antiAlias,
                                  child: image.isEmpty
                                      ? Icon(Icons.category_outlined,
                                          color: colors.primary, size: 29)
                                      : Image.network(
                                          image,
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) => Icon(
                                              Icons.category_outlined,
                                              color: colors.primary,
                                              size: 29),
                                        ),
                                ),
                                const SizedBox(height: 6),
                                Text(category,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700)),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Row(
                children: [
                  const Expanded(
                    child: Text('Popular products',
                        style: TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w900)),
                  ),
                  if (loading)
                    const SizedBox(
                      width: 15,
                      height: 15,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  else
                    Text('${products.length} items',
                        style: TextStyle(
                            color: colors.onSurfaceVariant, fontSize: 11)),
                ],
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
            sliver: SliverGrid(
              delegate: SliverChildBuilderDelegate(
                (context, index) {
                  if (showSkeleton && products.isEmpty) {
                    return _ProductSkeletonCard();
                  }
                  return _ProductCard(
                    product: products[index],
                    onTap: () => onProductTap(products[index]),
                    onAdd: () => onAdd(products[index]),
                  );
                },
                childCount: showSkeleton && products.isEmpty
                    ? 6
                    : products.length,
              ),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                crossAxisSpacing: 11,
                mainAxisSpacing: 11,
                childAspectRatio: .66,
              ),
            ),
          ),
          if (products.isEmpty && !showSkeleton)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(25, 16, 25, 50),
                child: Column(
                  children: [
                    Icon(Icons.inventory_2_outlined,
                        size: 42, color: colors.onSurfaceVariant),
                    const SizedBox(height: 10),
                    Text(
                      loadError != null
                          ? 'Catalogue unavailable'
                          : query.trim().isNotEmpty
                              ? 'No products match your search'
                              : 'No products available right now',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    if (loadError != null) ...[
                      const SizedBox(height: 6),
                      Text(loadError!,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: colors.onSurfaceVariant, fontSize: 12)),
                      TextButton.icon(
                        onPressed: loading ? null : onRefresh,
                        icon: const Icon(Icons.refresh),
                        label: const Text('Try again'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({
    required this.product,
    required this.onTap,
    required this.onAdd,
  });

  final dynamic product;
  final VoidCallback onTap;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final String? imageUrl = product.imageUrl as String?;
    final num price = (product.price as num?) ?? 0;
    final num discount = (product.discountPercent as num?) ?? 0;
    final String unit = product.unit?.toString() ?? '';
    final String name = product.name?.toString() ?? 'Product';
    final String seller = product.sellerName?.toString() ?? '';
    return Material(
      color: colors.surface,
      borderRadius: BorderRadius.circular(15),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(15),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Container(
                      color: colors.surfaceContainerHighest,
                      alignment: Alignment.center,
                      child: imageUrl == null || imageUrl.isEmpty
                          ? Icon(Icons.shopping_bag_outlined,
                              size: 54, color: colors.onSurfaceVariant)
                          : Image.network(
                              imageUrl,
                              fit: BoxFit.cover,
                              width: double.infinity,
                              errorBuilder: (_, __, ___) => Icon(
                                  Icons.shopping_bag_outlined,
                                  size: 54,
                                  color: colors.onSurfaceVariant),
                            ),
                    ),
                    if (discount > 0)
                      Positioned(
                        left: 7,
                        top: 7,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFF137A45),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${discount.toStringAsFixed(0)}% OFF',
                            style: const TextStyle(
                                color: Colors.white,
                                fontSize: 9,
                                fontWeight: FontWeight.w900),
                          ),
                        ),
                      ),
                    Positioned(
                      right: 6,
                      top: 6,
                      child: Material(
                        color: colors.surface.withValues(alpha: .92),
                        shape: const CircleBorder(),
                        child: IconButton(
                          constraints:
                              const BoxConstraints.tightFor(width: 31, height: 31),
                          padding: EdgeInsets.zero,
                          onPressed: onTap,
                          icon: const Icon(Icons.favorite_border_rounded,
                              size: 17),
                          tooltip: 'View product',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 8, 9, 9),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w800)),
                    if (seller.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(seller,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                              color: colors.onSurfaceVariant, fontSize: 10)),
                    ],
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        Flexible(
                          child: Text('₹${price.toStringAsFixed(0)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 15, fontWeight: FontWeight.w900)),
                        ),
                        if (unit.isNotEmpty)
                          Text(' / $unit',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: colors.onSurfaceVariant,
                                  fontSize: 9)),
                      ],
                    ),
                    const SizedBox(height: 7),
                    SizedBox(
                      width: double.infinity,
                      height: 34,
                      child: FilledButton.tonalIcon(
                        onPressed: onAdd,
                        icon: const Icon(Icons.add_shopping_cart, size: 15),
                        label: const Text('Add',
                            style: TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w800)),
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 7),
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductSkeletonCard extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final fill = Theme.of(context).colorScheme.surfaceContainerHighest;
    return Container(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                  color: fill, borderRadius: BorderRadius.circular(11)),
            ),
          ),
          const SizedBox(height: 9),
          Container(height: 11, width: 100, color: fill),
          const SizedBox(height: 7),
          Container(height: 13, width: 66, color: fill),
          const SizedBox(height: 9),
          Container(
              height: 32,
              width: double.infinity,
              decoration: BoxDecoration(
                  color: fill, borderRadius: BorderRadius.circular(9))),
        ],
      ),
    );
  }
}
