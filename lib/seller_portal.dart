import 'dart:io';
import 'package:image_picker/image_picker.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'revos_seller_tools.dart';

class SellerPortalPage extends StatefulWidget {
  const SellerPortalPage({super.key});
  @override
  State<SellerPortalPage> createState() => _SellerPortalPageState();
}

class _SellerPortalPageState extends State<SellerPortalPage> {
  final db = Supabase.instance.client;
  final store = TextEditingController(), owner = TextEditingController(), stateName = TextEditingController(), district = TextEditingController(), address = TextEditingController();
  final name = TextEditingController(), description = TextEditingController(), price = TextEditingController(), quantity = TextEditingController();
  Map<String, dynamic>? seller;
  List<Map<String, dynamic>> categories = [], products = [], fulfilments = [];
  String? categoryId;
  String unit = 'kg';
  XFile? selectedImage;
  bool loading = true, saving = false;
  String? failure;

  @override
  void initState() { super.initState(); _load(); }
  @override
  void dispose() {
    store.dispose(); owner.dispose(); stateName.dispose(); district.dispose(); address.dispose();
    name.dispose(); description.dispose(); price.dispose(); quantity.dispose(); super.dispose();
  }
  void note(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }
  Future<void> _load() async {
    final user = db.auth.currentUser;
    if (user == null) { setState(() => loading = false); return; }
    try {
      final s = await db.from('seller_profiles').select().eq('user_id', user.id).maybeSingle();
      final c = await db.from('categories').select('id,name').eq('is_active', true).order('sort_order');
      var p = <Map<String, dynamic>>[];
      var f = <Map<String, dynamic>>[];
      if (s != null && s['verification_status'] == 'approved') {
        p = List<Map<String, dynamic>>.from(await db.from('products').select('id,name,price,unit,available_quantity,status').eq('seller_id', s['id']).order('created_at', ascending: false));
        f = List<Map<String, dynamic>>.from(await db.from('seller_order_fulfillments').select('id,order_id,status,orders(id,created_at,delivery_address,order_items(quantity,unit_price,products(name)))').eq('seller_id', s['id']).order('updated_at', ascending: false));
      }
      if (!mounted) return;
      setState(() { seller = s; categories = List<Map<String, dynamic>>.from(c); products = p; fulfilments = f; loading = false; failure = null; });
    } catch (e) { if (mounted) setState(() { failure = e.toString(); loading = false; }); }
  }
  Widget field(TextEditingController c, String label, {bool number = false, int lines = 1}) =>
    Padding(padding: const EdgeInsets.only(bottom: 10), child: TextField(controller: c, maxLines: lines,
      keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
      decoration: InputDecoration(labelText: label, border: const OutlineInputBorder())));
  Future<void> apply() async {
    if (store.text.trim().isEmpty || owner.text.trim().isEmpty) { note('Store name and owner name are required.'); return; }
    setState(() => saving = true);
    try {
      await db.from('seller_profiles').insert({'user_id': db.auth.currentUser!.id, 'store_name': store.text.trim(), 'owner_name': owner.text.trim(), 'state': stateName.text.trim(), 'district': district.text.trim(), 'address': address.text.trim()});
      note('Seller application submitted for review.'); await _load();
    } catch (e) { note('Application failed: ' + e.toString()); }
    finally { if (mounted) setState(() => saving = false); }
  }
  Future<void> chooseProductImage() async {
    try {
      final picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1800,
      );
      if (picked != null && mounted) setState(() => selectedImage = picked);
    } catch (e) {
      note('Could not select image: $e');
    }
  }

  Future<void> updateFulfilment(String orderId, String status) async {
    try {
      await db.rpc('update_seller_order_fulfilment', params: {'p_order_id': orderId, 'p_status': status});
      note('Order updated: $status');
      await _load();
    } catch (e) { note('Order update failed: $e'); }
  }

  Future<void> addProduct() async {
    final amount = num.tryParse(price.text.trim()), stock = num.tryParse(quantity.text.trim());
    if (name.text.trim().isEmpty || amount == null || amount <= 0 || stock == null || stock < 0) { note('Enter product name, valid price and quantity.'); return; }
    setState(() => saving = true);
    try {
      final imagePaths = <String>[];
      if (selectedImage != null) {
        final userId = db.auth.currentUser!.id;
        final path = '$userId/${DateTime.now().microsecondsSinceEpoch}.jpg';
        await db.storage.from('product-images').upload(
          path,
          File(selectedImage!.path),
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
        );
        imagePaths.add(db.storage.from('product-images').getPublicUrl(path));
      }
      await db.from('products').insert({
        'seller_id': seller!['id'],
        'category_id': categoryId,
        'name': name.text.trim(),
        'description': description.text.trim(),
        'price': amount,
        'unit': unit,
        'available_quantity': stock,
        'state': seller!['state'],
        'district': seller!['district'],
        'image_paths': imagePaths,
        'status': 'pending_review',
      });
      name.clear(); description.clear(); price.clear(); quantity.clear();
      if (mounted) setState(() => selectedImage = null);
      note('Product submitted for admin approval.'); await _load();
    } catch (e) { note('Product save failed: ' + e.toString()); }
    finally { if (mounted) setState(() => saving = false); }
  }
  @override
  Widget build(BuildContext context) {
    if (db.auth.currentUser == null) return Scaffold(appBar: AppBar(title: const Text('Seller Centre')), body: const Center(child: Text('Sign in to apply as a seller.')));
    if (loading) return Scaffold(appBar: AppBar(title: const Text('Seller Centre')), body: const Center(child: CircularProgressIndicator()));
    if (failure != null) return Scaffold(appBar: AppBar(title: const Text('Seller Centre')), body: Center(child: Text('Could not load seller profile: ' + failure!)));
    if (seller == null) return Scaffold(appBar: AppBar(title: const Text('Become a seller')), body: ListView(padding: const EdgeInsets.all(16), children: [
      const Text('Start selling on Workly Farm', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
      const Text('Submit your business details. Your seller account stays pending until admin verification.'),
      const SizedBox(height: 16), field(store, 'Store / business name'), field(owner, 'Owner full name'),
      field(stateName, 'State'), field(district, 'District'), field(address, 'Business address', lines: 3),
      FilledButton(onPressed: saving ? null : apply, child: Text(saving ? 'Submitting...' : 'Submit seller application')),
    ]));
    if (seller!['verification_status'] != 'approved') return Scaffold(appBar: AppBar(title: const Text('Seller application')), body: Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [
      const Icon(Icons.hourglass_top, size: 54, color: Colors.orange), const SizedBox(height: 12),
      Text(seller!['verification_status'] == 'rejected' ? 'Application rejected' : 'Verification pending', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8), Text('Store: ' + seller!['store_name'].toString() + '\nAdmin approval is required before you can list products.', textAlign: TextAlign.center),
      OutlinedButton.icon(onPressed: _load, icon: const Icon(Icons.refresh), label: const Text('Refresh status')),
    ]))));
    return Scaffold(appBar: AppBar(title: const Text('Seller Centre'), actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh))]),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.storefront)), title: Text(seller!['store_name'].toString()), subtitle: const Text('Verified seller'), trailing: const Icon(Icons.verified, color: Colors.green))),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const RevosSellerToolsPage())),
          icon: const Icon(Icons.insights_outlined),
          label: const Text('Discounts & seller analytics'),
        ),
        const SizedBox(height: 16), const Text('Add a product', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10), field(name, 'Product name'), field(description, 'Description', lines: 3),
        DropdownButtonFormField<String>(value: categoryId, decoration: const InputDecoration(labelText: 'Category', border: OutlineInputBorder()),
          items: categories.map((c) => DropdownMenuItem<String>(value: c['id'].toString(), child: Text(c['name'].toString()))).toList(), onChanged: (v) => setState(() => categoryId = v)),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: saving ? null : chooseProductImage,
          icon: const Icon(Icons.photo_library_outlined),
          label: Text(selectedImage == null ? 'Choose product photo' : 'Change product photo'),
        ),
        if (selectedImage != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.file(File(selectedImage!.path), height: 150, width: double.infinity, fit: BoxFit.cover),
            ),
          ),
        field(price, 'Price (INR)', number: true),
        Row(children: [Expanded(child: field(quantity, 'Stock quantity', number: true)), const SizedBox(width: 10),
          Expanded(child: DropdownButtonFormField<String>(value: unit, decoration: const InputDecoration(labelText: 'Unit', border: OutlineInputBorder()),
            items: ['kg','quintal','tonne','piece','bag','litre'].map((v) => DropdownMenuItem<String>(value: v, child: Text(v))).toList(), onChanged: (v) => setState(() => unit = v ?? 'kg')))]),
        FilledButton.icon(onPressed: saving ? null : addProduct, icon: const Icon(Icons.add), label: Text(saving ? 'Saving...' : 'Submit for approval')),
        const SizedBox(height: 22), const Text('Your products', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (products.isEmpty) const ListTile(title: Text('No products listed yet')),
        ...products.map((p) => Card(child: ListTile(title: Text(p['name'].toString()), subtitle: Text('INR ' + p['price'].toString() + ' / ' + p['unit'].toString() + ' • Stock ' + p['available_quantity'].toString()), trailing: Chip(label: Text(p['status'].toString().replaceAll('_', ' ')))))),
        const SizedBox(height: 22),
        const Text('Customer orders', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (fulfilments.isEmpty) const ListTile(title: Text('No orders for your store yet')),
        ...fulfilments.map((f) {
          final order = f['orders'] is Map ? f['orders'] as Map : <String, dynamic>{};
          final address = order['delivery_address'] is Map ? order['delivery_address'] as Map : <String, dynamic>{};
          final items = order['order_items'] is List ? order['order_items'] as List : <dynamic>[];
          final status = f['status'].toString();
          final next = switch (status) {
            'pending' => 'confirmed',
            'confirmed' => 'packed',
            'packed' => 'shipped',
            'shipped' => 'delivered',
            _ => null,
          };
          final itemSummary = items.map((item) {
            final row = item is Map ? item : <String, dynamic>{};
            final product = row['products'] is Map ? row['products'] as Map : <String, dynamic>{};
            return '${product['name'] ?? 'Product'} × ${row['quantity'] ?? 0}';
          }).join(', ');
          return Card(child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Order #${f['order_id'].toString().substring(0, 8)}', style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(itemSummary.isEmpty ? 'Order items' : itemSummary),
              Text('Deliver to: ${address['name'] ?? ''}, ${address['district'] ?? ''}, ${address['state'] ?? ''} • ${address['pincode'] ?? ''}'),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: Text('Status: ${status.toUpperCase()}', style: const TextStyle(fontWeight: FontWeight.w700))),
                if (next != null) FilledButton.tonal(
                  onPressed: saving ? null : () => updateFulfilment(f['order_id'].toString(), next),
                  child: Text('Mark $next'),
                ),
              ]),
            ]),
          ));
        }),
      ]));
  }
}

class FarmAdminPage extends StatefulWidget {
  const FarmAdminPage({super.key});
  @override
  State<FarmAdminPage> createState() => _FarmAdminPageState();
}
class _FarmAdminPageState extends State<FarmAdminPage> {
  final db = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> sellers, products;
  @override
  void initState() { super.initState(); refresh(); }
  void refresh() {
    sellers = db.from('seller_profiles').select('id,store_name,owner_name,state,district').eq('verification_status', 'pending').order('created_at');
    products = db.from('products').select('id,name,price,unit').eq('status', 'pending_review').order('created_at');
  }
  Future<void> moderate(String table, String id, String field, String value) async {
    try { await db.from(table).update({field: value}).eq('id', id); if (mounted) setState(refresh); }
    catch (e) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Moderation failed: ' + e.toString()))); }
  }
  @override
  Widget build(BuildContext context) => Scaffold(appBar: AppBar(title: const Text('Admin moderation'), actions: [IconButton(onPressed: () => setState(refresh), icon: const Icon(Icons.refresh))]),
    body: FutureBuilder<List<dynamic>>(future: Future.wait([sellers, products]), builder: (context, snap) {
      if (snap.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
      if (snap.hasError) return Center(child: Text('Admin access unavailable: ' + snap.error.toString()));
      final ss = snap.data![0] as List<Map<String, dynamic>>, ps = snap.data![1] as List<Map<String, dynamic>>;
      return ListView(padding: const EdgeInsets.all(16), children: [
        const Text('Seller applications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (ss.isEmpty) const ListTile(title: Text('No pending sellers')),
        ...ss.map((s) => Card(child: ListTile(title: Text(s['store_name'].toString()), subtitle: Text(s['owner_name'].toString() + ' • ' + (s['district'] ?? '').toString() + ', ' + (s['state'] ?? '').toString()), trailing: Wrap(children: [
          IconButton(onPressed: () => moderate('seller_profiles', s['id'].toString(), 'verification_status', 'approved'), icon: const Icon(Icons.check_circle, color: Colors.green)),
          IconButton(onPressed: () => moderate('seller_profiles', s['id'].toString(), 'verification_status', 'rejected'), icon: const Icon(Icons.cancel, color: Colors.red)),
        ])))),
        const SizedBox(height: 20), const Text('Products awaiting review', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (ps.isEmpty) const ListTile(title: Text('No pending products')),
        ...ps.map((p) => Card(child: ListTile(title: Text(p['name'].toString()), subtitle: Text('INR ' + p['price'].toString() + ' / ' + p['unit'].toString()), trailing: Wrap(children: [
          IconButton(onPressed: () => moderate('products', p['id'].toString(), 'status', 'active'), icon: const Icon(Icons.check_circle, color: Colors.green)),
          IconButton(onPressed: () => moderate('products', p['id'].toString(), 'status', 'rejected'), icon: const Icon(Icons.cancel, color: Colors.red)),
        ])))),
      ]);
    }));
}
