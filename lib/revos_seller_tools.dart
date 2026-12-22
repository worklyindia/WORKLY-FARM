import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RevosSellerToolsPage extends StatefulWidget {
  const RevosSellerToolsPage({super.key});
  @override
  State<RevosSellerToolsPage> createState() => _RevosSellerToolsPageState();
}

class _RevosSellerToolsPageState extends State<RevosSellerToolsPage> {
  final db = Supabase.instance.client;
  bool loading = true;
  String? error;
  Map<String, dynamic>? seller;
  List<Map<String, dynamic>> products = [];
  List<Map<String, dynamic>> monthly = [];
  int followers = 0;

  @override
  void initState() {
    super.initState();
    load();
  }

  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final user = db.auth.currentUser;
      if (user == null) throw Exception('Sign in required.');
      final profile = await db.from('seller_profiles').select('id,store_name,verification_status')
          .eq('user_id', user.id).maybeSingle();
      if (profile == null || profile['verification_status'] != 'approved') {
        throw Exception('An approved seller account is required.');
      }
      final id = profile['id'].toString();
      final rows = await db.from('products')
          .select('id,name,price,unit,status,discount_percent,discount_starts_at,discount_ends_at')
          .eq('seller_id', id).order('created_at', ascending: false);
      final count = await db.rpc('get_seller_follower_count', params: {'p_seller_id': id});
      final sales = await db.rpc('get_my_seller_monthly_sales');
      if (!mounted) return;
      setState(() {
        seller = Map<String, dynamic>.from(profile);
        products = List<Map<String, dynamic>>.from(rows);
        followers = (count as num).toInt();
        monthly = List<Map<String, dynamic>>.from(sales as List);
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); loading = false; });
    }
  }

  Future<void> editDiscount(Map<String, dynamic> product) async {
    final controller = TextEditingController(text: (product['discount_percent'] ?? 0).toString());
    final formKey = GlobalKey<FormState>();
    final value = await showDialog<double>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Discount • ${product['name']}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Discount percentage', suffixText: '%', helperText: 'Enter 0 to remove the discount (maximum 90%).'),
            validator: (text) {
              final n = num.tryParse(text ?? '');
              if (n == null || n < 0 || n > 90) return 'Enter a value from 0 to 90.';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () {
            if (formKey.currentState!.validate()) Navigator.pop(context, double.parse(controller.text));
          }, child: const Text('Save discount')),
        ],
      ),
    );
    controller.dispose();
    if (value == null) return;
    try {
      await db.from('products').update({'discount_percent': value}).eq('id', product['id']);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Discount updated.')));
      await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Discount update failed: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return Scaffold(appBar: AppBar(title: const Text('Seller growth')), body: const Center(child: CircularProgressIndicator()));
    if (error != null) return Scaffold(appBar: AppBar(title: const Text('Seller growth')), body: Center(child: Padding(
      padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12),
        OutlinedButton(onPressed: load, child: const Text('Retry')),
      ]),
    )));
    final totalSales = monthly.fold<num>(0, (sum, row) => sum + ((row['gross_sales'] as num?) ?? 0));
    final delivered = monthly.fold<int>(0, (sum, row) => sum + ((row['delivered_orders'] as num?)?.toInt() ?? 0));
    return Scaffold(
      appBar: AppBar(title: const Text('Seller growth'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
      body: RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: Padding(padding: const EdgeInsets.all(16), child: Row(children: [
          const Icon(Icons.people_alt_outlined, size: 34, color: Color(0xFF176B3A)),
          const SizedBox(width: 14),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(followers.toString(), style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
            const Text('Store followers'),
          ])),
          const Icon(Icons.trending_up, color: Color(0xFF176B3A)),
        ]))),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: _metric('Delivered orders', delivered.toString(), Icons.local_shipping_outlined)),
          const SizedBox(width: 10),
          Expanded(child: _metric('Gross sales', '₹${totalSales.toStringAsFixed(0)}', Icons.currency_rupee)),
        ]),
        const SizedBox(height: 22),
        const Text('Monthly sales • last 12 months', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        if (monthly.isEmpty) const ListTile(title: Text('No delivered sales recorded yet.')),
        ...monthly.map((row) => ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(row['month_start'].toString()),
          subtitle: Text('${row['delivered_orders']} delivered orders'),
          trailing: Text('₹${(row['gross_sales'] as num? ?? 0).toStringAsFixed(0)}', style: const TextStyle(fontWeight: FontWeight.w800)),
        )),
        const Divider(height: 28),
        const Text('Product promotions', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        const Text('Set a discount on your approved product listings.'),
        const SizedBox(height: 8),
        if (products.isEmpty) const ListTile(title: Text('No products found.')),
        ...products.map((product) {
          final discount = (product['discount_percent'] as num?) ?? 0;
          return Card(child: ListTile(
            title: Text(product['name'].toString()),
            subtitle: Text('₹${product['price']} / ${product['unit']} • ${product['status']}'),
            leading: CircleAvatar(child: Text(discount > 0 ? '${discount.toStringAsFixed(0)}%' : '—')),
            trailing: IconButton(icon: const Icon(Icons.local_offer_outlined), tooltip: 'Edit discount', onPressed: () => editDiscount(product)),
          ));
        }),
      ])),
    );
  }

  Widget _metric(String label, String value, IconData icon) => Card(child: Padding(
    padding: const EdgeInsets.all(14),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Icon(icon, color: const Color(0xFF176B3A)), const SizedBox(height: 8),
      Text(value, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
      Text(label, style: const TextStyle(fontSize: 12, color: Colors.black54)),
    ]),
  ));
}
