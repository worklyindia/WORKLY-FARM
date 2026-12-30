import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminFulfillmentChargesPage extends StatefulWidget {
  const AdminFulfillmentChargesPage({super.key});
  @override State<AdminFulfillmentChargesPage> createState() => _AdminFulfillmentChargesPageState();
}
class _AdminFulfillmentChargesPageState extends State<AdminFulfillmentChargesPage> {
  final db = Supabase.instance.client;
  final invoice = TextEditingController(), amount = TextEditingController(), orderId = TextEditingController(), shipmentId = TextEditingController();
  String? sellerId;
  String chargeType = 'pick_pack';
  bool loading = true, saving = false;
  String? error;
  List<Map<String, dynamic>> sellers = [], charges = [];
  bool syncingSrf = false;
  Map<String, dynamic>? srfResult;
  String? srfError;
  @override void initState() { super.initState(); load(); }
  @override void dispose() { invoice.dispose(); amount.dispose(); orderId.dispose(); shipmentId.dispose(); super.dispose(); }
  Future<void> load() async {
    setState(() { loading = true; error = null; });
    try {
      final user = db.auth.currentUser;
      if (user == null) throw Exception('Sign in required.');
      final profile = await db.from('profiles').select('role').eq('id', user.id).maybeSingle();
      if (profile?['role'] != 'admin') throw Exception('Admin access required.');
      sellers = List<Map<String, dynamic>>.from(await db.from('seller_profiles').select('id,store_name').order('store_name'));
      charges = List<Map<String, dynamic>>.from(await db.from('seller_fulfillment_charges').select('id,seller_id,order_id,charge_type,amount,provider_invoice_ref,charge_status,charged_at,seller:seller_profiles(store_name)').order('charged_at', ascending: false).limit(100));
      if (sellerId == null && sellers.isNotEmpty) sellerId = sellers.first['id'].toString();
    } catch (e) { error = e.toString(); }
    if (mounted) setState(() => loading = false);
  }
  Future<void> record() async {
    final value = double.tryParse(amount.text.trim());
    if (sellerId == null || invoice.text.trim().isEmpty || value == null || value <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Select seller and enter a valid invoice reference and amount.'))); return;
    }
    if (chargeType != 'storage' && orderId.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Order ID is required for this charge type.'))); return;
    }
    setState(() => saving = true);
    try {
      final response = await db.functions.invoke('shiprocket-fulfillment-charges', body: {
        'seller_id': sellerId, 'provider_invoice_ref': invoice.text.trim(),
        'charges': [{'charge_type': chargeType, 'amount': value,
          if (orderId.text.trim().isNotEmpty) 'order_id': orderId.text.trim(),
          if (shipmentId.text.trim().isNotEmpty) 'shipment_id': shipmentId.text.trim()}],
      });
      if (response.status < 200 || response.status >= 300) throw Exception(response.data?['error'] ?? 'Charge could not be recorded.');
      final results = response.data is Map ? response.data['results'] as List? : null;
      final first = results != null && results.isNotEmpty ? results.first : null;
      final duplicate = first is Map && first['duplicate'] == true;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(duplicate ? 'This invoice charge was already recorded. No second debit was made.' : 'Verified fulfilment charge recorded and debited from Seller Wallet.')));
      amount.clear(); orderId.clear(); shipmentId.clear();
      await load();
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Charge Failed: $e')));
    } finally { if (mounted) setState(() => saving = false); }
  }
  Future<void> syncSrf() async {
    setState(() { syncingSrf = true; srfError = null; });
    try {
      final response = await db.functions.invoke('shiprocket-srf-sync', body: const {});
      if (response.status < 200 || response.status >= 300) {
        throw Exception(response.data is Map ? response.data['error'] ?? 'SRF API check failed.' : 'SRF API check failed.');
      }
      final data = Map<String, dynamic>.from(response.data as Map);
      if (mounted) setState(() { srfResult = data; srfError = null; });
    } catch (e) {
      if (mounted) setState(() { srfError = e.toString(); srfResult = null; });
    } finally {
      if (mounted) setState(() => syncingSrf = false);
    }
  }
  String _inventoryDisplayName(Map row) {\n    final raw = (row['name'] ?? '').toString().trim();\n    if (raw.isEmpty || const {'email', 'password', 'token', 'id'}.contains(raw.toLowerCase())) return 'Unverified Inventory Record';\n    return raw;\n  }\n  String money(dynamic value) => '₹${(value as num? ?? 0).toStringAsFixed(2)}';
  String date(dynamic raw) {
    final d = DateTime.tryParse(raw?.toString() ?? '');
    if (d == null) return '—';
    final x = d.toLocal();
    return '${x.day.toString().padLeft(2, '0')}/${x.month.toString().padLeft(2, '0')}/${x.year} ${x.hour % 12 == 0 ? 12 : x.hour % 12}:${x.minute.toString().padLeft(2, '0')} ${x.hour >= 12 ? 'PM' : 'AM'}';
  }
  @override Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Fulfilment Charges'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
      body: loading ? const Center(child: CircularProgressIndicator()) : error != null
        ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text(error!)))
        : RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(16), children: [
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Shiprocket Fulfilment API Connection', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            const Text('Check SRF orders and Shiprocket inventory from your connected account. Inventory uses the general Shiprocket Inventory API and does not prove SRF warehouse bin-level stock. This check is read-only: it does not create shipments, move stock or debit a wallet.'),
            const SizedBox(height: 12),
            SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: syncingSrf ? null : syncSrf, icon: syncingSrf ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.sync), label: Text(syncingSrf ? 'Checking SRF API…' : 'Check SRF API Connection'))),
            if (srfError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('SRF Check Failed: $srfError', style: const TextStyle(color: Colors.red))),
            if (srfResult != null) ...[
              const SizedBox(height: 10),
              Text('Connected: ${srfResult!['connected'] == true ? 'Yes' : 'No'}', style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('SRF Orders On First Page: ${srfResult!['srf_order_rows_first_page'] ?? 0}'),
              Text('General Shiprocket Inventory On First Page: ${srfResult!['inventory_rows_first_page'] ?? 0}'),
              Text('Shiprocket Product Catalogue On First Page: ${srfResult!['product_catalog_rows_first_page'] ?? 0}'),
              Text('Checked: ${date(srfResult!['synced_at'])}'),
              if ((srfResult!['notice'] ?? '').toString().isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(srfResult!['notice'].toString(), style: const TextStyle(fontSize: 12))),
              const Divider(height: 20),
              const Text('Recent SRF Orders', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final row in (srfResult!['orders'] as List? ?? const []).take(10)) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text('Order: ${row['channel_order_id'] ?? row['shiprocket_order_id'] ?? 'Not Provided'}'), subtitle: Text('Fulfilment: ${row['fulfillment_status']} • Status: ${row['status']}'), trailing: Text((row['warehouse_code'] ?? '').toString())),
              const Divider(height: 20),
              const Text('Shiprocket Product Catalogue (Account Catalogue, Not Warehouse Stock)', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final row in (srfResult!['products'] as List? ?? const []).take(10)) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text((row['name'] ?? 'Unnamed Product').toString()), subtitle: Text('SKU: ${row['sku'] ?? 'Not Provided'} • Status: ${row['status'] ?? 'Not Provided'}'), trailing: Text('ID: ${row['product_id'] ?? '—'}')),
              const Divider(height: 20),
              const Text('General Shiprocket Inventory (Not SRF Warehouse Confirmation)', style: TextStyle(fontWeight: FontWeight.w800)),
              for (final row in (srfResult!['inventory'] as List? ?? const []).take(10)) ListTile(dense: true, contentPadding: EdgeInsets.zero, title: Text(_inventoryDisplayName(row)), subtitle: Text('SKU: ${row['sku'] ?? 'Not Provided'} • Blocked: ${row['blocked_quantity'] ?? 0}'), trailing: Text('Available: ${row['available_quantity'] ?? 0}')),
            ],
          ]))),
          Card(child: Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Record Verified Warehouse Invoice', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            const Text('Enter only the actual amount shown on a confirmed Shiprocket Fulfilment invoice. This records a separate Seller Wallet debit.'),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(value: sellerId, decoration: const InputDecoration(labelText: 'Seller'), items: sellers.map((s) => DropdownMenuItem(value: s['id'].toString(), child: Text((s['store_name'] ?? 'Seller').toString(), overflow: TextOverflow.ellipsis))).toList(), onChanged: saving ? null : (v) => setState(() => sellerId = v)),
            const SizedBox(height: 10),
            TextField(controller: invoice, decoration: const InputDecoration(labelText: 'Invoice Reference')),
            const SizedBox(height: 10),
            DropdownButtonFormField<String>(value: chargeType, decoration: const InputDecoration(labelText: 'Charge Type'), items: const [
              DropdownMenuItem(value: 'storage', child: Text('Warehouse Storage')),
              DropdownMenuItem(value: 'pick_pack', child: Text('Picking And Packing')),
              DropdownMenuItem(value: 'fulfillment', child: Text('Fulfilment / Handling')),
              DropdownMenuItem(value: 'dispatch', child: Text('Warehouse Dispatch')),
              DropdownMenuItem(value: 'other', child: Text('Other Verified Charge')),
            ], onChanged: saving ? null : (v) => setState(() => chargeType = v ?? 'pick_pack')),
            const SizedBox(height: 10),
            TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Actual Invoice Amount (₹)')),
            if (chargeType != 'storage') ...[
              const SizedBox(height: 10),
              TextField(controller: orderId, decoration: const InputDecoration(labelText: 'Workly Mart Managed Order ID')),
            ],
            const SizedBox(height: 10),
            TextField(controller: shipmentId, decoration: const InputDecoration(labelText: 'Shipment ID (Optional)')),
            const SizedBox(height: 14),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: saving ? null : record, icon: saving ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.account_balance_wallet_outlined), label: Text(saving ? 'Recording…' : 'Record And Debit Seller Wallet'))),
          ]))),
          const SizedBox(height: 14),
          const Text('Recent Fulfilment Charges', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          if (charges.isEmpty) const Padding(padding: EdgeInsets.symmetric(vertical: 18), child: Text('No fulfilment charges recorded yet.')),
          for (final row in charges) Card(child: ListTile(
            leading: const Icon(Icons.warehouse_outlined),
            title: Text('${(row['seller'] as Map?)?['store_name'] ?? 'Seller'} • ${money(row['amount'])}', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${row['charge_type'].toString().replaceAll('_', ' ').toUpperCase()} • Invoice: ${row['provider_invoice_ref']}\nOrder: ${row['order_id'] ?? 'Warehouse-Level'} • ${date(row['charged_at'])}'),
            isThreeLine: true, trailing: const Icon(Icons.check_circle, color: Colors.green),
          )),
        ])),
    );
  }
}
