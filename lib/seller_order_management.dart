import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SellerOrderManagementPage extends StatefulWidget {
  const SellerOrderManagementPage({super.key, required this.sellerId});
  final String sellerId;
  @override State<SellerOrderManagementPage> createState() => _SellerOrderManagementPageState();
}

class _SellerOrderManagementPageState extends State<SellerOrderManagementPage> with SingleTickerProviderStateMixin {
  final db = Supabase.instance.client;
  late TabController tabs;
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> orders = [], refunds = [], returns = [];
  @override void initState() { super.initState(); tabs = TabController(length: 2, vsync: this); load(); }
  @override void dispose() { tabs.dispose(); super.dispose(); }

  Future<void> load() async {
    if (mounted) setState(() { loading = true; error = null; });
    try {
      final o = List<Map<String, dynamic>>.from(await db.from('seller_order_fulfillments')
        .select('id,order_id,status,updated_at,orders(id,created_at,status,subtotal,total_amount,delivery_fee,payment_method,payment_status,delivery_address,customer:profiles!orders_customer_id_fkey(full_name,phone),order_items(id,product_id,quantity,unit_price,products(name,unit,image_paths,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm)),shiprocket_shipments(id,shipment_id,awb_code,courier_name,current_status,tracking_url,label_url,manifest_url,etd))')
        .eq('seller_id', widget.sellerId).order('updated_at', ascending: false));
      final ids = o.map((x) => x['order_id'].toString()).toList();
      var rf = <Map<String, dynamic>>[], rt = <Map<String, dynamic>>[];
      if (ids.isNotEmpty) {
        rf = List<Map<String, dynamic>>.from(await db.from('order_refund_requests')
          .select('id,order_id,reason,status,requested_amount,admin_note,reviewed_at,created_at')
          .inFilter('order_id', ids).order('created_at', ascending: false));
        rt = List<Map<String, dynamic>>.from(await db.from('shiprocket_returns')
          .select('id,order_id,return_reference,awb_code,courier_name,tracking_url,label_url,return_reason,status,current_status,etd,created_at,updated_at')
          .eq('seller_id', widget.sellerId).order('created_at', ascending: false));
      }
      if (mounted) setState(() { orders = o; refunds = rf; returns = rt; loading = false; });
    } catch (e) { if (mounted) setState(() { error = e.toString(); loading = false; }); }
  }

  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Order Management'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))],
      bottom: TabBar(controller: tabs, tabs: [Tab(text: 'Orders ${orders.length}'), Tab(text: 'Refunds ${refunds.length + returns.length}') ])),
    body: loading ? const Center(child: CircularProgressIndicator())
      : error != null ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text('Could Not Load Order Details: $error')))
      : TabBarView(controller: tabs, children: [
        orders.isEmpty ? const Center(child: Text('No Customer Orders Yet')) : RefreshIndicator(
          onRefresh: load,
          child: ListView.builder(padding: const EdgeInsets.all(12), itemCount: orders.length, itemBuilder: (context, i) {
            final f = orders[i], o = _map(f['orders']), a = _map(o['delivery_address']), c = _map(o['customer']);
            final items = o['order_items'] is List ? o['order_items'] as List : [];
            final first = items.isNotEmpty ? _map(items.first) : <String, dynamic>{};
            final p = _map(first['products']), images = p['image_paths'] is List ? p['image_paths'] as List : [];
            final code = f['order_id'].toString(), status = f['status']?.toString() ?? 'Processing';
            return Card(child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SellerOrderDetailsPage(fulfilment: f))).then((_) => load()),
              child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text('Order #${_short(code)}', style: const TextStyle(fontWeight: FontWeight.w900))), _status(status)]),
                const SizedBox(height: 10),
                Row(children: [
                  if (images.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(images.first.toString(), width: 68, height: 68, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 68, height: 68, child: Icon(Icons.image_not_supported))))
                  else const SizedBox(width: 68, height: 68, child: Icon(Icons.inventory_2_outlined)),
                  const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(p['name']?.toString() ?? 'Order Items', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text('${items.length} Product Type(s) • Qty ${_totalQty(items)}'),
                    Text('₹${o['total_amount'] ?? o['subtotal'] ?? '—'} • ${o['payment_status'] ?? 'Payment Pending'}'),
                  ]))
                ]),
                const SizedBox(height: 8),
                Text('Customer: ${c['full_name'] ?? a['name'] ?? 'Customer'} • ${c['phone'] ?? a['phone'] ?? 'Contact Not Available'}'),
                Text('Deliver To: ${_address(a)}', maxLines: 2, overflow: TextOverflow.ellipsis),
                Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SellerOrderDetailsPage(fulfilment: f))).then((_) => load()), icon: const Icon(Icons.open_in_new, size: 17), label: const Text('Full Details')))
              ]))));
          })),
        _SellerRefundsTab(refunds: refunds, returns: returns, onRefresh: load),
      ]),
  );
}

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
String _short(String v) => v.length > 8 ? v.substring(0, 8) : v;
String _address(Map a) => [a['address_line1'] ?? a['address'] ?? a['line1'], a['address_line2'] ?? a['line2'], a['landmark'], a['city'], a['district'], a['state'], a['pincode'] ?? a['postal_code']].where((v) => v != null && v.toString().trim().isNotEmpty).join(', ');
double _totalQty(List items) => items.fold<double>(0, (v, x) => v + ((_map(x)['quantity'] as num?)?.toDouble() ?? 0));
Widget _status(String value) => Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.green.withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: Text(value.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)));

class SellerOrderDetailsPage extends StatelessWidget {
  const SellerOrderDetailsPage({super.key, required this.fulfilment});
  final Map<String, dynamic> fulfilment;
  @override Widget build(BuildContext context) {
    final o = _map(fulfilment['orders']), a = _map(o['delivery_address']), c = _map(o['customer']);
    final items = o['order_items'] is List ? o['order_items'] as List : [];
    final raw = o['shiprocket_shipments'];
    final ship = raw is List ? (raw.isNotEmpty ? _map(raw.first) : <String, dynamic>{}) : _map(raw);
    final booked = (ship['shipment_id'] != null && ship['shipment_id'].toString().isNotEmpty) || (ship['awb_code'] != null && ship['awb_code'].toString().isNotEmpty);
    final id = fulfilment['order_id'].toString();
    return Scaffold(appBar: AppBar(title: const Text('Order Details')), body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Order #${_short(id)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        Text('Order Date: ${o['created_at'] ?? '—'}'), Text('Order Status: ${fulfilment['status'] ?? o['status'] ?? 'Processing'}'),
        Text('Payment: ${o['payment_method'] ?? '—'} • ${o['payment_status'] ?? '—'}'),
        Text('Order Total: ₹${o['total_amount'] ?? o['subtotal'] ?? '—'}'),
      ]))),
      const SizedBox(height: 12), const Text('Customer Contact', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      Card(child: ListTile(leading: const Icon(Icons.person_outline), title: Text(c['full_name']?.toString() ?? a['name']?.toString() ?? 'Customer'), subtitle: Text('Mobile: ${c['phone'] ?? a['phone'] ?? 'Not Available'}\nEmail: ${a['email'] ?? 'Not Provided'}'), isThreeLine: true)),
      const SizedBox(height: 12), const Text('Complete Delivery Address', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a['name']?.toString() ?? c['full_name']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.w800)),
        SelectableText(_address(a)), Text('Mobile: ${a['phone'] ?? c['phone'] ?? 'Not Available'}'),
        if (a['email'] != null) Text('Email: ${a['email']}'),
        if (a['delivery_instructions'] != null) Text('Instructions: ${a['delivery_instructions']}'),
      ]))),
      const SizedBox(height: 12), const Text('Products Ordered', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      for (final rawItem in items) if (rawItem is Map) _SellerOrderedProduct(item: _map(rawItem)),
      if (!booked) Card(color: Theme.of(context).colorScheme.secondaryContainer, child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Seller Packing Preparation', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        const Text('Keep The Ordered Products Ready Before Shipment Booking. Verify Product Quantity, Quality, Safe Packaging And Parcel Measurements.'),
        const SizedBox(height: 8),
        for (final label in ['Product Quantity Checked', 'Product Quality Checked', 'Secure Packaging Ready', 'Package Weight And Dimensions Measured'])
          Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [const Icon(Icons.check_box_outline_blank, size: 18), const SizedBox(width: 8), Expanded(child: Text(label))])),
        const SizedBox(height: 6),
        const Text('Use Actual Packed Parcel Weight And Dimensions During Shipment Booking. Product Listing Measurements Are Reference Only.', style: TextStyle(fontSize: 12)),
      ]))),
      if (booked) Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Shipment Booked', style: TextStyle(fontWeight: FontWeight.w900)),
        Text('AWB: ${ship['awb_code'] ?? 'Pending'}'), Text('Courier: ${ship['courier_name'] ?? 'Assigned By Delivery Service'}'), Text('Status: ${ship['current_status'] ?? 'Booked'}'),
        if (ship['tracking_url'] != null) SelectableText('Tracking: ${ship['tracking_url']}'),
        if (ship['label_url'] != null) SelectableText('Shipping Label: ${ship['label_url']}'),
        if (ship['manifest_url'] != null) SelectableText('Manifest: ${ship['manifest_url']}'),
        if (ship['etd'] != null) Text('Estimated Delivery: ${ship['etd']}'),
      ]))),
    ]));
  }
}

class _SellerOrderedProduct extends StatelessWidget {
  const _SellerOrderedProduct({required this.item}); final Map<String, dynamic> item;
  @override Widget build(BuildContext context) {
    final p = _map(item['products']), imgs = p['image_paths'] is List ? p['image_paths'] as List : [];
    final qty = (item['quantity'] as num?) ?? 0, price = (item['unit_price'] as num?) ?? 0;
    return Card(child: Padding(padding: const EdgeInsets.all(12), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (imgs.isNotEmpty) ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.network(imgs.first.toString(), width: 82, height: 82, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox(width: 82, height: 82, child: Icon(Icons.image_not_supported))))
      else const SizedBox(width: 82, height: 82, child: Icon(Icons.inventory_2_outlined)),
      const SizedBox(width: 12), Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(p['name']?.toString() ?? 'Product', style: const TextStyle(fontWeight: FontWeight.w900)),
        Text('Quantity: $qty ${p['unit'] ?? ''}'), Text('Unit Price: ₹$price'), Text('Line Total: ₹${(qty * price).toStringAsFixed(2)}'),
        if (p['shipping_weight_kg'] != null) Text('Listed Product Weight: ${p['shipping_weight_kg']} Kg'),
        if (p['shipping_length_cm'] != null || p['shipping_breadth_cm'] != null || p['shipping_height_cm'] != null) Text('Listed Dimensions: ${p['shipping_length_cm'] ?? '—'} × ${p['shipping_breadth_cm'] ?? '—'} × ${p['shipping_height_cm'] ?? '—'} Cm'),
      ]))
    ])));
  }
}

class _SellerRefundsTab extends StatelessWidget {
  const _SellerRefundsTab({required this.refunds, required this.returns, required this.onRefresh});
  final List<Map<String, dynamic>> refunds, returns; final Future<void> Function() onRefresh;
  @override Widget build(BuildContext context) => RefreshIndicator(onRefresh: onRefresh, child: ListView(padding: const EdgeInsets.all(12), children: [
    const Text('Refund Requests', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    if (refunds.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('No Refund Requests Yet')),
    for (final r in refunds) Card(child: ExpansionTile(title: Text('Order #${_short(r['order_id'].toString())}'), subtitle: Text('₹${r['requested_amount']} • ${r['status'].toString().replaceAll('_', ' ').toUpperCase()}'), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
      Text('Reason: ${r['reason']}'), Text('Requested: ${r['created_at']}'),
      if (r['reviewed_at'] != null) Text('Reviewed: ${r['reviewed_at']}'),
      if (r['admin_note'] != null) Text('Update: ${r['admin_note']}'),
      const Text('Refund Approval And Payment Are Managed By The Marketplace. Seller Cannot Issue Or Cancel A Customer Refund.'),
    ])),
    const SizedBox(height: 16), const Text('Product Returns And Reverse Pickup', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w900)),
    if (returns.isEmpty) const Padding(padding: EdgeInsets.all(14), child: Text('No Return Pickups Yet')),
    for (final r in returns) Card(child: ExpansionTile(title: Text('Return ${r['return_reference']}'), subtitle: Text('${r['current_status'] ?? r['status'] ?? 'Status Pending'} • AWB ${r['awb_code'] ?? 'Not Assigned'}'), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14), children: [
      Text('Reason: ${r['return_reason']}'), Text('Courier: ${r['courier_name'] ?? 'Pending'}'),
      if (r['tracking_url'] != null) SelectableText('Tracking: ${r['tracking_url']}'),
      if (r['label_url'] != null) SelectableText('Return Label: ${r['label_url']}'),
      if (r['etd'] != null) Text('Expected Pickup / Return: ${r['etd']}'), Text('Updated: ${r['updated_at']}'),
    ])),
  ]));
}
