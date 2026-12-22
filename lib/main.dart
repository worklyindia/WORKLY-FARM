import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'seller_portal.dart';

const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');
bool get supabaseConfigured => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (supabaseConfigured) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabasePublishableKey);
  }
  runApp(const WorklyFarmApp());
}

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
  const FarmProduct({
    required this.name,
    required this.category,
    required this.price,
    required this.unit,
    required this.emoji,
    required this.tag,
    this.id,
  });

  final String? id;
  final String name;
  final String category;
  final num price;
  final String unit;
  final String emoji;
  final String tag;

  factory FarmProduct.fromMap(Map<String, dynamic> row) {
    final categoryName = (row['categories'] is Map)
        ? (row['categories']['name']?.toString() ?? 'Farm products')
        : 'Farm products';
    return FarmProduct(
      id: row['id']?.toString(),
      name: row['name']?.toString() ?? 'Farm product',
      category: categoryName,
      price: (row['price'] as num?) ?? 0,
      unit: row['unit']?.toString() ?? 'kg',
      emoji: _emojiFor(categoryName),
      tag: 'Verified listing',
    );
  }
}

String _emojiFor(String category) {
  switch (category.toLowerCase()) {
    case 'grains': return '🌾';
    case 'pulses': return '🫘';
    case 'fruits': return '🍎';
    case 'vegetables': return '🥬';
    case 'oilseeds': return '🥜';
    case 'spices': return '🌶️';
    default: return '🌱';
  }
}

const demoProducts = <FarmProduct>[
  FarmProduct(name: 'Premium Wheat', category: 'Grains', price: 2650, unit: 'quintal', emoji: '🌾', tag: 'Fresh harvest'),
  FarmProduct(name: 'Basmati Rice', category: 'Grains', price: 4200, unit: 'quintal', emoji: '🍚', tag: 'Quality checked'),
  FarmProduct(name: 'Groundnut', category: 'Oilseeds', price: 5800, unit: 'quintal', emoji: '🥜', tag: 'Direct from farm'),
  FarmProduct(name: 'Fresh Onion', category: 'Vegetables', price: 24, unit: 'kg', emoji: '🧅', tag: 'New arrival'),
  FarmProduct(name: 'Yellow Maize', category: 'Grains', price: 2250, unit: 'quintal', emoji: '🌽', tag: 'Bulk available'),
  FarmProduct(name: 'Red Chilli', category: 'Spices', price: 145, unit: 'kg', emoji: '🌶️', tag: 'Sun dried'),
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
  bool loading = false;
  List<FarmProduct> products = demoProducts;
  final categories = const ['All', 'Grains', 'Pulses', 'Vegetables', 'Fruits', 'Oilseeds', 'Spices'];

  @override
  void initState() {
    super.initState();
    _loadProducts();
  }

  Future<void> _loadProducts() async {
    if (!supabaseConfigured) return;
    setState(() => loading = true);
    try {
      final rows = await Supabase.instance.client
          .from('products')
          .select('id,name,price,unit,categories(name)')
          .eq('status', 'active')
          .order('created_at', ascending: false);
      if (!mounted) return;
      setState(() => products = rows.map((row) => FarmProduct.fromMap(row)).toList());
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not load live products. Showing sample catalogue.')),
      );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  Future<void> _addToCart(FarmProduct product) async {
    if (!supabaseConfigured || product.id == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Connect Supabase and sign in to use the live cart.')),
      );
      return;
    }
    final client = Supabase.instance.client;
    if (client.auth.currentUser == null) {
      await _showAuth();
      return;
    }
    try {
      await client.from('cart_items').upsert({
        'user_id': client.auth.currentUser!.id,
        'product_id': product.id,
        'quantity': 1,
      }, onConflict: 'user_id,product_id');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Added to cart')));
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cart update failed: $error')));
      }
    }
  }

  Future<void> _showAuth() async {
    if (!supabaseConfigured) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add Supabase URL and publishable key to enable account sign-in.')),
      );
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AuthSheet(),
    );
    if (mounted) setState(() {});
  }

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
          IconButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const _CartPage())),
            icon: const Icon(Icons.shopping_cart_outlined),
            tooltip: 'Cart',
          ),
          IconButton(onPressed: _loadProducts, icon: const Icon(Icons.refresh), tooltip: 'Refresh products'),
          IconButton(onPressed: _showAuth, icon: const Icon(Icons.person_outline), tooltip: 'Account'),
        ],
      ),
      body: IndexedStack(index: tab, children: [
        _home(filtered),
        _categoriesPage(),
        const _OrdersPage(),
        _AccountPage(onSignIn: _showAuth),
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
    return RefreshIndicator(
      onRefresh: _loadProducts,
      child: CustomScrollView(slivers: [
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
            return ChoiceChip(
              label: Text(item),
              selected: category == item,
              onSelected: (_) => setState(() => category = item),
            );
          },
        ))),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
          child: Row(children: [
            const Expanded(child: Text('Popular products', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800))),
            if (loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
          ]),
        )),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
          sliver: SliverGrid(
            delegate: SliverChildBuilderDelegate(
              (context, index) => _ProductCard(product: filtered[index], onAdd: () => _addToCart(filtered[index])),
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
      ]),
    );
  }

  Widget _categoriesPage() => ListView(
    padding: const EdgeInsets.all(16),
    children: categories.where((item) => item != 'All').map((item) => Card(
      child: ListTile(
        leading: CircleAvatar(backgroundColor: const Color(0xFFE8F2E8), child: Text(_emojiFor(item))),
        title: Text(item, style: const TextStyle(fontWeight: FontWeight.w700)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => setState(() { category = item; tab = 0; }),
      ),
    )).toList(),
  );
}

class _CartPage extends StatefulWidget {
  const _CartPage();

  @override
  State<_CartPage> createState() => _CartPageState();
}

class _CartPageState extends State<_CartPage> {
  late Future<List<Map<String, dynamic>>> cartFuture;

  @override
  void initState() {
    super.initState();
    cartFuture = _loadCart();
  }

  Future<List<Map<String, dynamic>>> _loadCart() async {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) return [];
    return Supabase.instance.client
        .from('cart_items')
        .select('id,quantity,products(name,price,unit)')
        .order('created_at', ascending: false);
  }

  void _refresh() => setState(() => cartFuture = _loadCart());

  Future<void> _checkout() async {
    final formKey = GlobalKey<FormState>();
    final customerName = TextEditingController();
    final phone = TextEditingController();
    final deliveryAddress = TextEditingController();
    final stateName = TextEditingController();
    final district = TextEditingController();
    final pincode = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delivery details'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Form(
          key: formKey,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextFormField(controller: customerName, decoration: const InputDecoration(labelText: 'Full name'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null),
            TextFormField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '10-digit mobile number'), validator: (v) => (v == null || !RegExp(r'^[6-9][0-9]{9}
    if (quantity <= 0) {
      await Supabase.instance.client.from('cart_items').delete().eq('id', id);
    } else {
      await Supabase.instance.client.from('cart_items').update({'quantity': quantity}).eq('id', id);
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Cart')),
        body: const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Sign in to use your cart', subtitle: 'Your selected farm products will appear here.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My Cart')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: cartFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please try again later.');
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Your cart is empty', subtitle: 'Explore the marketplace and add products.');
          num total = 0;
          for (final row in rows) {
            final product = row['products'];
            if (product is Map) total += ((product['price'] as num?) ?? 0) * ((row['quantity'] as num?) ?? 0);
          }
          return Column(children: [
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final product = row['products'] is Map ? row['products'] as Map : <String, dynamic>{};
                final quantity = (row['quantity'] as num?) ?? 1;
                return Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const CircleAvatar(backgroundColor: Color(0xFFEFF5EC), child: Icon(Icons.grass, color: Color(0xFF176B3A))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(product['name']?.toString() ?? 'Farm product', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('₹${product['price'] ?? 0} / ${product['unit'] ?? 'unit'}'),
                    ])),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity - 1), icon: const Icon(Icons.remove_circle_outline)),
                    Text(quantity.toString()),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity + 1), icon: const Icon(Icons.add_circle_outline)),
                  ]),
                ));
              },
            )),
            SafeArea(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const Text('Subtotal', style: TextStyle(color: Colors.black54)),
                  Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ])),
                FilledButton(onPressed: _checkout, child: const Text('Place COD order')),
              ]),
            )),
          ]);
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onAdd});
  final FarmProduct product;
  final VoidCallback onAdd;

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
            onPressed: onAdd, child: const Text('Add to cart'),
          )),
        ],
      )),
    ]),
  );
}

class _AuthSheet extends StatefulWidget {
  const _AuthSheet();

  @override
  State<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<_AuthSheet> {
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  bool registering = false;
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (email.text.trim().isEmpty || password.text.length < 6 ||
        (registering && fullName.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid details. Password must be at least 6 characters.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'full_name': fullName.text.trim()},
        );
        if (mounted) {
          final message = response.session == null
              ? 'Account created. Check your email to confirm, then sign in.'
              : 'Account created successfully.';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
          Navigator.pop(context);
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
        if (mounted) Navigator.pop(context);
      }
    } on AuthException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $error')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(registering ? 'Create your account' : 'Welcome to Workly Farm',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('Sign in to manage your cart and orders.'),
        const SizedBox(height: 18),
        if (registering) TextField(controller: fullName, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
        if (registering) const SizedBox(height: 12),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (min 6 characters)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : submit,
          child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registering ? 'Create account' : 'Sign in'),
        ),
        TextButton(
          onPressed: busy ? null : () => setState(() => registering = !registering),
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Farm? Create account'),
        ),
      ],
    )),
  );
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your orders', subtitle: 'Sign in to view your purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select('id,status,subtotal,created_at').order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders unavailable', subtitle: 'Please try again later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Your purchases will appear here.');
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            return Card(child: ListTile(
              title: Text('Order #${row['id'].toString().substring(0, 8)}'),
              subtitle: Text(row['status'].toString()),
              trailing: Text('₹${row['subtotal']}'),
            ));
          },
        );
      },
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured) {
      return _accountContent(context, null);
    }
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) =>
          _accountContent(context, Supabase.instance.client.auth.currentUser),
    );
  }

  Widget _accountContent(BuildContext context, User? user) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 36)),
      const SizedBox(height: 14),
      Text(user?.email ?? 'Welcome to Workly Farm', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(user == null ? 'Sign in to access your account and orders.' : 'Your account is connected.'),
      const SizedBox(height: 18),
      if (user == null)
        FilledButton.icon(onPressed: onSignIn, icon: const Icon(Icons.login), label: const Text('Sign in / Register'))
      else
        OutlinedButton.icon(
          onPressed: () => Supabase.instance.client.auth.signOut(),
          icon: const Icon(Icons.logout), label: const Text('Sign out'),
        ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () {
          if (!supabaseConfigured) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Connect Supabase to register as a seller.')));
            return;
          }
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SellerPortalPage()));
        },
        icon: const Icon(Icons.storefront_outlined),
        label: const Text('Sell on Workly Farm'),
      ),
      if (user != null && supabaseConfigured)
        FutureBuilder<Map<String, dynamic>?>(
          future: Supabase.instance.client.from('profiles').select('role').eq('id', user.id).maybeSingle(),
          builder: (context, snapshot) {
            if (snapshot.data?['role'] != 'admin') return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FarmAdminPage())),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Admin moderation'),
              ),
            );
          },
        ),
      const SizedBox(height: 8),
      if (!supabaseConfigured)
        const Padding(
          padding: EdgeInsets.only(top: 18),
          child: Text('Demo mode: add Supabase credentials to enable live accounts and catalogue.', textAlign: TextAlign.center),
        ),
    ]),
  ));
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage({required this.icon, required this.title, required this.subtitle});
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
).hasMatch(v.trim())) ? 'Enter a valid Indian mobile number' : null),
            TextFormField(controller: deliveryAddress, maxLines: 2, decoration: const InputDecoration(labelText: 'House / street / village'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter delivery address' : null),
            TextFormField(controller: district, decoration: const InputDecoration(labelText: 'District'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter district' : null),
            TextFormField(controller: stateName, decoration: const InputDecoration(labelText: 'State'), validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter state' : null),
            TextFormField(controller: pincode, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: '6-digit PIN code'), validator: (v) => (v == null || !RegExp(r'^[0-9]{6}
    if (quantity <= 0) {
      await Supabase.instance.client.from('cart_items').delete().eq('id', id);
    } else {
      await Supabase.instance.client.from('cart_items').update({'quantity': quantity}).eq('id', id);
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Cart')),
        body: const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Sign in to use your cart', subtitle: 'Your selected farm products will appear here.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My Cart')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: cartFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please try again later.');
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Your cart is empty', subtitle: 'Explore the marketplace and add products.');
          num total = 0;
          for (final row in rows) {
            final product = row['products'];
            if (product is Map) total += ((product['price'] as num?) ?? 0) * ((row['quantity'] as num?) ?? 0);
          }
          return Column(children: [
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final product = row['products'] is Map ? row['products'] as Map : <String, dynamic>{};
                final quantity = (row['quantity'] as num?) ?? 1;
                return Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const CircleAvatar(backgroundColor: Color(0xFFEFF5EC), child: Icon(Icons.grass, color: Color(0xFF176B3A))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(product['name']?.toString() ?? 'Farm product', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('₹${product['price'] ?? 0} / ${product['unit'] ?? 'unit'}'),
                    ])),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity - 1), icon: const Icon(Icons.remove_circle_outline)),
                    Text(quantity.toString()),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity + 1), icon: const Icon(Icons.add_circle_outline)),
                  ]),
                ));
              },
            )),
            SafeArea(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const Text('Subtotal', style: TextStyle(color: Colors.black54)),
                  Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ])),
                FilledButton(onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checkout will be enabled after delivery and payment setup.')));
                }, child: const Text('Continue')),
              ]),
            )),
          ]);
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onAdd});
  final FarmProduct product;
  final VoidCallback onAdd;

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
            onPressed: onAdd, child: const Text('Add to cart'),
          )),
        ],
      )),
    ]),
  );
}

class _AuthSheet extends StatefulWidget {
  const _AuthSheet();

  @override
  State<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<_AuthSheet> {
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  bool registering = false;
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (email.text.trim().isEmpty || password.text.length < 6 ||
        (registering && fullName.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid details. Password must be at least 6 characters.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'full_name': fullName.text.trim()},
        );
        if (mounted) {
          final message = response.session == null
              ? 'Account created. Check your email to confirm, then sign in.'
              : 'Account created successfully.';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
          Navigator.pop(context);
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
        if (mounted) Navigator.pop(context);
      }
    } on AuthException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $error')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(registering ? 'Create your account' : 'Welcome to Workly Farm',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('Sign in to manage your cart and orders.'),
        const SizedBox(height: 18),
        if (registering) TextField(controller: fullName, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
        if (registering) const SizedBox(height: 12),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (min 6 characters)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : submit,
          child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registering ? 'Create account' : 'Sign in'),
        ),
        TextButton(
          onPressed: busy ? null : () => setState(() => registering = !registering),
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Farm? Create account'),
        ),
      ],
    )),
  );
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your orders', subtitle: 'Sign in to view your purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select('id,status,subtotal,created_at').order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders unavailable', subtitle: 'Please try again later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Your purchases will appear here.');
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            return Card(child: ListTile(
              title: Text('Order #${row['id'].toString().substring(0, 8)}'),
              subtitle: Text(row['status'].toString()),
              trailing: Text('₹${row['subtotal']}'),
            ));
          },
        );
      },
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured) {
      return _accountContent(context, null);
    }
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) =>
          _accountContent(context, Supabase.instance.client.auth.currentUser),
    );
  }

  Widget _accountContent(BuildContext context, User? user) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 36)),
      const SizedBox(height: 14),
      Text(user?.email ?? 'Welcome to Workly Farm', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(user == null ? 'Sign in to access your account and orders.' : 'Your account is connected.'),
      const SizedBox(height: 18),
      if (user == null)
        FilledButton.icon(onPressed: onSignIn, icon: const Icon(Icons.login), label: const Text('Sign in / Register'))
      else
        OutlinedButton.icon(
          onPressed: () => Supabase.instance.client.auth.signOut(),
          icon: const Icon(Icons.logout), label: const Text('Sign out'),
        ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () {
          if (!supabaseConfigured) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Connect Supabase to register as a seller.')));
            return;
          }
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SellerPortalPage()));
        },
        icon: const Icon(Icons.storefront_outlined),
        label: const Text('Sell on Workly Farm'),
      ),
      if (user != null && supabaseConfigured)
        FutureBuilder<Map<String, dynamic>?>(
          future: Supabase.instance.client.from('profiles').select('role').eq('id', user.id).maybeSingle(),
          builder: (context, snapshot) {
            if (snapshot.data?['role'] != 'admin') return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FarmAdminPage())),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Admin moderation'),
              ),
            );
          },
        ),
      const SizedBox(height: 8),
      if (!supabaseConfigured)
        const Padding(
          padding: EdgeInsets.only(top: 18),
          child: Text('Demo mode: add Supabase credentials to enable live accounts and catalogue.', textAlign: TextAlign.center),
        ),
    ]),
  ));
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage({required this.icon, required this.title, required this.subtitle});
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
).hasMatch(v.trim())) ? 'Enter a valid PIN code' : null),
          ]),
        ))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dialogContext, false), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(dialogContext, true);
          }, child: const Text('Place COD order')),
        ],
      ),
    );
    if (confirmed != true) {
      customerName.dispose(); phone.dispose(); deliveryAddress.dispose(); stateName.dispose(); district.dispose(); pincode.dispose();
      return;
    }
    try {
      final orderId = await Supabase.instance.client.rpc('place_order_from_cart', params: {
        'p_delivery_address': {
          'name': customerName.text.trim(),
          'phone': phone.text.trim(),
          'address': deliveryAddress.text.trim(),
          'district': district.text.trim(),
          'state': stateName.text.trim(),
          'pincode': pincode.text.trim(),
        },
      });
      if (mounted) _refresh();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Order placed: ' + orderId.toString())));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Checkout failed: ' + error.toString())));
    } finally {
      customerName.dispose(); phone.dispose(); deliveryAddress.dispose(); stateName.dispose(); district.dispose(); pincode.dispose();
    }
  }

  Future<void> _changeQuantity(String id, num quantity) async {
    if (quantity <= 0) {
      await Supabase.instance.client.from('cart_items').delete().eq('id', id);
    } else {
      await Supabase.instance.client.from('cart_items').update({'quantity': quantity}).eq('id', id);
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('My Cart')),
        body: const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Sign in to use your cart', subtitle: 'Your selected farm products will appear here.'),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('My Cart')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: cartFuture,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Cart unavailable', subtitle: 'Please try again later.');
          final rows = snapshot.data ?? [];
          if (rows.isEmpty) return const _EmptyPage(icon: Icons.shopping_cart_outlined, title: 'Your cart is empty', subtitle: 'Explore the marketplace and add products.');
          num total = 0;
          for (final row in rows) {
            final product = row['products'];
            if (product is Map) total += ((product['price'] as num?) ?? 0) * ((row['quantity'] as num?) ?? 0);
          }
          return Column(children: [
            Expanded(child: ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: rows.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, index) {
                final row = rows[index];
                final product = row['products'] is Map ? row['products'] as Map : <String, dynamic>{};
                final quantity = (row['quantity'] as num?) ?? 1;
                return Card(child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    const CircleAvatar(backgroundColor: Color(0xFFEFF5EC), child: Icon(Icons.grass, color: Color(0xFF176B3A))),
                    const SizedBox(width: 12),
                    Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(product['name']?.toString() ?? 'Farm product', style: const TextStyle(fontWeight: FontWeight.w800)),
                      Text('₹${product['price'] ?? 0} / ${product['unit'] ?? 'unit'}'),
                    ])),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity - 1), icon: const Icon(Icons.remove_circle_outline)),
                    Text(quantity.toString()),
                    IconButton(onPressed: () => _changeQuantity(row['id'].toString(), quantity + 1), icon: const Icon(Icons.add_circle_outline)),
                  ]),
                ));
              },
            )),
            SafeArea(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  const Text('Subtotal', style: TextStyle(color: Colors.black54)),
                  Text('₹${total.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                ])),
                FilledButton(onPressed: () {
                  ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Checkout will be enabled after delivery and payment setup.')));
                }, child: const Text('Continue')),
              ]),
            )),
          ]);
        },
      ),
    );
  }
}

class _ProductCard extends StatelessWidget {
  const _ProductCard({required this.product, required this.onAdd});
  final FarmProduct product;
  final VoidCallback onAdd;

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
            onPressed: onAdd, child: const Text('Add to cart'),
          )),
        ],
      )),
    ]),
  );
}

class _AuthSheet extends StatefulWidget {
  const _AuthSheet();

  @override
  State<_AuthSheet> createState() => _AuthSheetState();
}

class _AuthSheetState extends State<_AuthSheet> {
  final email = TextEditingController();
  final password = TextEditingController();
  final fullName = TextEditingController();
  bool registering = false;
  bool busy = false;

  @override
  void dispose() {
    email.dispose();
    password.dispose();
    fullName.dispose();
    super.dispose();
  }

  Future<void> submit() async {
    if (email.text.trim().isEmpty || password.text.length < 6 ||
        (registering && fullName.text.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter valid details. Password must be at least 6 characters.')),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final auth = Supabase.instance.client.auth;
      if (registering) {
        final response = await auth.signUp(
          email: email.text.trim(),
          password: password.text,
          data: {'full_name': fullName.text.trim()},
        );
        if (mounted) {
          final message = response.session == null
              ? 'Account created. Check your email to confirm, then sign in.'
              : 'Account created successfully.';
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
          Navigator.pop(context);
        }
      } else {
        await auth.signInWithPassword(email: email.text.trim(), password: password.text);
        if (mounted) Navigator.pop(context);
      }
    } on AuthException catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(error.message)));
    } catch (error) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Sign-in failed: $error')));
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.viewInsetsOf(context).bottom + 20),
    child: SingleChildScrollView(child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(registering ? 'Create your account' : 'Welcome to Workly Farm',
          style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 6),
        const Text('Sign in to manage your cart and orders.'),
        const SizedBox(height: 18),
        if (registering) TextField(controller: fullName, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
        if (registering) const SizedBox(height: 12),
        TextField(controller: email, keyboardType: TextInputType.emailAddress, decoration: const InputDecoration(labelText: 'Email', border: OutlineInputBorder())),
        const SizedBox(height: 12),
        TextField(controller: password, obscureText: true, decoration: const InputDecoration(labelText: 'Password (min 6 characters)', border: OutlineInputBorder())),
        const SizedBox(height: 16),
        FilledButton(
          onPressed: busy ? null : submit,
          child: busy ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) : Text(registering ? 'Create account' : 'Sign in'),
        ),
        TextButton(
          onPressed: busy ? null : () => setState(() => registering = !registering),
          child: Text(registering ? 'Already have an account? Sign in' : 'New to Workly Farm? Create account'),
        ),
      ],
    )),
  );
}

class _OrdersPage extends StatelessWidget {
  const _OrdersPage();

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured || Supabase.instance.client.auth.currentUser == null) {
      return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'Your orders', subtitle: 'Sign in to view your purchases.');
    }
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: Supabase.instance.client.from('orders').select('id,status,subtotal,created_at').order('created_at', ascending: false),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
        if (snapshot.hasError) return const _EmptyPage(icon: Icons.cloud_off_outlined, title: 'Orders unavailable', subtitle: 'Please try again later.');
        final rows = snapshot.data ?? [];
        if (rows.isEmpty) return const _EmptyPage(icon: Icons.receipt_long_outlined, title: 'No orders yet', subtitle: 'Your purchases will appear here.');
        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: rows.length,
          itemBuilder: (context, index) {
            final row = rows[index];
            return Card(child: ListTile(
              title: Text('Order #${row['id'].toString().substring(0, 8)}'),
              subtitle: Text(row['status'].toString()),
              trailing: Text('₹${row['subtotal']}'),
            ));
          },
        );
      },
    );
  }
}

class _AccountPage extends StatelessWidget {
  const _AccountPage({required this.onSignIn});
  final VoidCallback onSignIn;

  @override
  Widget build(BuildContext context) {
    if (!supabaseConfigured) {
      return _accountContent(context, null);
    }
    return StreamBuilder<AuthState>(
      stream: Supabase.instance.client.auth.onAuthStateChange,
      builder: (context, snapshot) =>
          _accountContent(context, Supabase.instance.client.auth.currentUser),
    );
  }

  Widget _accountContent(BuildContext context, User? user) => Center(child: Padding(
    padding: const EdgeInsets.all(24),
    child: Column(mainAxisSize: MainAxisSize.min, children: [
      const CircleAvatar(radius: 34, child: Icon(Icons.person_outline, size: 36)),
      const SizedBox(height: 14),
      Text(user?.email ?? 'Welcome to Workly Farm', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      Text(user == null ? 'Sign in to access your account and orders.' : 'Your account is connected.'),
      const SizedBox(height: 18),
      if (user == null)
        FilledButton.icon(onPressed: onSignIn, icon: const Icon(Icons.login), label: const Text('Sign in / Register'))
      else
        OutlinedButton.icon(
          onPressed: () => Supabase.instance.client.auth.signOut(),
          icon: const Icon(Icons.logout), label: const Text('Sign out'),
        ),
      const SizedBox(height: 12),
      OutlinedButton.icon(
        onPressed: () {
          if (!supabaseConfigured) {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Connect Supabase to register as a seller.')));
            return;
          }
          Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const SellerPortalPage()));
        },
        icon: const Icon(Icons.storefront_outlined),
        label: const Text('Sell on Workly Farm'),
      ),
      if (user != null && supabaseConfigured)
        FutureBuilder<Map<String, dynamic>?>(
          future: Supabase.instance.client.from('profiles').select('role').eq('id', user.id).maybeSingle(),
          builder: (context, snapshot) {
            if (snapshot.data?['role'] != 'admin') return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(top: 8),
              child: FilledButton.tonalIcon(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const FarmAdminPage())),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: const Text('Admin moderation'),
              ),
            );
          },
        ),
      const SizedBox(height: 8),
      if (!supabaseConfigured)
        const Padding(
          padding: EdgeInsets.only(top: 18),
          child: Text('Demo mode: add Supabase credentials to enable live accounts and catalogue.', textAlign: TextAlign.center),
        ),
    ]),
  ));
}

class _EmptyPage extends StatelessWidget {
  const _EmptyPage({required this.icon, required this.title, required this.subtitle});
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
