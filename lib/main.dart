import 'package:flutter/material.dart';

void main() => runApp(const WorklyFarmApp());

class WorklyFarmApp extends StatelessWidget {
  const WorklyFarmApp({super.key});

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF176B3A);
    return MaterialApp(
      title: 'Workly Farm',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(seedColor: green, brightness: Brightness.light),
        scaffoldBackgroundColor: const Color(0xFFF7F8F5),
        appBarTheme: const AppBarTheme(backgroundColor: Color(0xFFF7F8F5), elevation: 0),
      ),
      home: const FarmHomePage(),
    );
  }
}

class FarmProduct {
  const FarmProduct(this.name, this.category, this.price, this.unit, this.emoji, this.tag);
  final String name;
  final String category;
  final int price;
  final String unit;
  final String emoji;
  final String tag;
}

const products = <FarmProduct>[
  FarmProduct('Premium Wheat', 'Grains', 2650, 'quintal', '🌾', 'Fresh harvest'),
  FarmProduct('Basmati Rice', 'Grains', 4200, 'quintal', '🍚', 'Quality checked'),
  FarmProduct('Groundnut', 'Oilseeds', 5800, 'quintal', '🥜', 'Direct from farm'),
  FarmProduct('Fresh Onion', 'Vegetables', 24, 'kg', '🧅', 'New arrival'),
  FarmProduct('Yellow Maize', 'Grains', 2250, 'quintal', '🌽', 'Bulk available'),
  FarmProduct('Red Chilli', 'Spices', 145, 'kg', '🌶️', 'Sun dried'),
];

class FarmHomePage extends StatefulWidget {
  const FarmHomePage({super.key});

  @override
  State<FarmHomePage> createState() => _FarmHomePageState();
}

class _FarmHomePageState extends State<FarmHomePage> {
  int tab = 0;
  String category = 'All';
  String query = '';
  final categories = const ['All', 'Grains', 'Pulses', 'Vegetables', 'Fruits', 'Oilseeds', 'Spices'];

  @override
  Widget build(BuildContext context) {
    final filtered = products.where((p) {
      final matchesCategory = category == 'All' || p.category == category;
      final matchesQuery = p.name.toLowerCase().contains(query.toLowerCase());
      return matchesCategory && matchesQuery;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Row(children: [
          Icon(Icons.agriculture, color: Color(0xFF176B3A), size: 28),
          SizedBox(width: 8),
          Text('WORKLY FARM', style: TextStyle(fontWeight: FontWeight.w900, letterSpacing: 0.4)),
        ]),
        actions: [
          IconButton(onPressed: () {}, icon: const Icon(Icons.location_on_outlined), tooltip: 'Choose location'),
          IconButton(onPressed: () {}, icon: const Icon(Icons.shopping_cart_outlined), tooltip: 'Cart'),
        ],
      ),
      body: IndexedStack(index: tab, children: [
        _home(filtered),
        const _PlaceholderPage(icon: Icons.category_outlined, title: 'Categories', subtitle: 'Explore crops and farm essentials'),
        const _PlaceholderPage(icon: Icons.receipt_long_outlined, title: 'My Orders', subtitle: 'Your purchases will appear here'),
        const _PlaceholderPage(icon: Icons.person_outline, title: 'My Account', subtitle: 'Sign in to manage your account'),
      ]),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (value) => setState(() => tab = value),
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Home'),
          NavigationDestination(icon: Icon(Icons.grid_view_outlined), label: 'Categories'),
          NavigationDestination(icon: Icon(Icons.receipt_long_outlined), label: 'Orders'),
          NavigationDestination(icon: Icon(Icons.person_outline), label: 'Account'),
        ],
      ),
    );
  }

  Widget _home(List<FarmProduct> filtered) {
    return CustomScrollView(slivers: [
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
        child: TextField(
          onChanged: (value) => setState(() => query = value),
          decoration: InputDecoration(
            hintText: 'Search wheat, rice, vegetables...',
            prefixIcon: const Icon(Icons.search),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none),
          ),
        ),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(22),
            gradient: const LinearGradient(colors: [Color(0xFF145B32), Color(0xFF398B4E)]),
          ),
          child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('FROM FARM TO YOU', style: TextStyle(color: Colors.white70, fontWeight: FontWeight.bold, letterSpacing: 1.1)),
            SizedBox(height: 8),
            Text('Buy fresh. Sell better.', style: TextStyle(color: Colors.white, fontSize: 25, fontWeight: FontWeight.w900)),
            SizedBox(height: 6),
            Text('A marketplace built for Indian agriculture.', style: TextStyle(color: Colors.white)),
          ]),
        ),
      )),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 22, 16, 10),
        child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          const Text('Shop by category', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          TextButton(onPressed: () => setState(() => tab = 1), child: const Text('See all')),
        ]),
      )),
      SliverToBoxAdapter(child: SizedBox(height: 92, child: ListView.separated(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        scrollDirection: Axis.horizontal,
        itemCount: categories.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final item = categories[index];
          final selected = category == item;
          return ChoiceChip(label: Text(item), selected: selected, onSelected: (_) => setState(() => category = item));
        },
      ))),
      SliverToBoxAdapter(child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
        child: Text('Popular products', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
      )),
      SliverPadding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        sliver: SliverGrid(
          delegate: SliverChildBuilderDelegate(
            (context, index) => _ProductCard(product: filtered[index]),
            childCount: filtered.length,
          ),
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 2, mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 0.78,
          ),
        ),
      ),
      if (filtered.isEmpty) const SliverToBoxAdapter(child: Padding(
        padding: EdgeInsets.all(30), child: Center(child: Text('No products found')),
      )),
    ]);
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product});
  final FarmProduct product;

  @override
  Widget build(BuildContext context) => Card(
    color: Colors.white,
    elevation: 0,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: Color(0xFFE9ECE7))),
    clipBehavior: Clip.antiAlias,
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(child: Container(
        width: double.infinity, color: const Color(0xFFEFF5EC),
        child: Center(child: Text(product.emoji, style: const TextStyle(fontSize: 58))),
      )),
      Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(product.tag, style: const TextStyle(color: Color(0xFF39834C), fontSize: 11, fontWeight: FontWeight.w700)),
          const SizedBox(height: 4),
          Text(product.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 5),
          Text('₹${product.price} / ${product.unit}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.tonal(
            onPressed: () {}, child: const Text('View product'),
          )),
        ],
      )),
    ]),
  );
}

class _PlaceholderPage extends StatelessWidget {
  const _PlaceholderPage({required this.icon, required this.title, required this.subtitle});
  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      Icon(icon, size: 54, color: const Color(0xFF176B3A)),
      const SizedBox(height: 14),
      Text(title, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(subtitle, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
    ]),
  ));
}
