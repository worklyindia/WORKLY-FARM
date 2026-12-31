import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import 'seller_invoice.dart';

class SellerOrderManagementPage extends StatefulWidget {
  const SellerOrderManagementPage({super.key, required this.sellerId});
  final String sellerId;
  @override State<SellerOrderManagementPage> createState() => _SellerOrderManagementPageState();
}

class _SellerOrderManagementPageState extends State<SellerOrderManagementPage> with SingleTickerProviderStateMixin {
  final db = Supabase.instance.client;
  bool loading = true;
  String? error;
  List<Map<String, dynamic>> orders = [], refunds = [], returns = [];
  Timer? _refreshTimer;
  @override void initState() {
    super.initState();
    load();
    _refreshTimer = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted && !loading) load(showLoading: false);
    });
  }
  @override void dispose() { _refreshTimer?.cancel(); super.dispose(); }

  Future<void> load({bool showLoading = true}) async {
    if (mounted && showLoading) setState(() { loading = true; error = null; });
    try {
      final o = List<Map<String, dynamic>>.from(await db.from('seller_order_fulfillments')
        .select('id,order_id,status,updated_at,orders(id,created_at,status,subtotal,total_amount,delivery_fee,delivery_quote,payment_method,payment_status,delivery_address,customer:profiles!orders_customer_id_fkey(full_name,phone),order_items(id,seller_id,product_id,quantity,unit_price,products(name,unit,image_paths,hsn_code,gst_rate,gst_price_inclusive,shipping_weight_kg,shipping_length_cm,shipping_breadth_cm,shipping_height_cm,shipping_package_type)),shiprocket_shipments(id,seller_id,order_item_id,unit_index,parcel_label,units_per_parcel,shipment_id,awb_code,courier_name,current_status,pickup_status,pickup_requested_at,pickup_request_id,pickup_error,delivery_charge,delivery_charge_source,tracking_url,label_url,manifest_url,etd,raw_tracking))')
        .eq('seller_id', widget.sellerId).order('updated_at', ascending: false));
      // Fetch customer login emails through a seller-authorized Edge Function.
      // Auth emails are intentionally not exposed by the public profiles relation.
      if (o.isNotEmpty) {
        try {
          final contactResponse = await db.functions.invoke('seller-order-contacts', body: {
            'order_ids': o.map((x) => x['order_id'].toString()).toList(),
          });
          if (contactResponse.status >= 200 && contactResponse.status < 300) {
            final payload = _map(contactResponse.data);
            final contacts = payload['contacts'] is List ? payload['contacts'] as List : [];
            final emailByOrder = <String, String>{};
            for (final raw in contacts) {
              final contact = _map(raw);
              final email = contact['email']?.toString().trim() ?? '';
              if (email.isNotEmpty) emailByOrder[contact['order_id'].toString()] = email;
            }
            for (final fulfillment in o) {
              final email = emailByOrder[fulfillment['order_id'].toString()];
              if (email == null) continue;
              final order = _map(fulfillment['orders']);
              final customer = _map(order['customer']);
              customer['email'] = email;
              order['customer'] = customer;
              final address = _map(order['delivery_address']);
              address['email'] = email;
              order['delivery_address'] = address;
              fulfillment['orders'] = order;
            }
          }
        } catch (_) {
          // Keep order details available even if contact lookup is temporarily unavailable.
        }
      }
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
    appBar: AppBar(title: const Text('Orders & Refunds'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator())
      : error != null ? Center(child: Padding(padding: const EdgeInsets.all(20), child: Text('Could Not Load Order Details: $error')))
      : orders.isEmpty ? const Center(child: Text('No Orders Or Refund Activity Yet'))
      : RefreshIndicator(onRefresh: load, child: ListView.builder(
          padding: const EdgeInsets.all(12), itemCount: orders.length, itemBuilder: (context, i) {
            final f = orders[i], o = _map(f['orders']), a = _map(o['delivery_address']), c = _map(o['customer']);
            final allItems = o['order_items'] is List ? o['order_items'] as List : [];
            final items = allItems.where((raw) => _map(raw)['seller_id']?.toString() == widget.sellerId).toList();
            final first = items.isNotEmpty ? _map(items.first) : <String, dynamic>{};
            final p = _map(first['products']), images = p['image_paths'] is List ? p['image_paths'] as List : [];
            final code = f['order_id'].toString();
            final orderStatus = o['status']?.toString() ?? '';
            final status = orderStatus.toLowerCase().contains('cancel') ? 'Order Cancelled' : (f['status']?.toString() ?? 'Processing');
            final orderRefunds = refunds.where((r) => r['order_id']?.toString() == code).toList();
            final orderReturns = returns.where((r) => r['order_id']?.toString() == code).toList();
            return Card(child: InkWell(borderRadius: BorderRadius.circular(12), onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SellerOrderDetailsPage(fulfilment: f, sellerId: widget.sellerId))).then((_) => load()),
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
                if (orderRefunds.isNotEmpty || orderReturns.isNotEmpty) ...[
                  const Divider(height: 22),
                  for (final r in orderRefunds) Container(
                    width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.secondaryContainer.withOpacity(.55), borderRadius: BorderRadius.circular(10)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [const Icon(Icons.currency_exchange, size: 18), const SizedBox(width: 7), const Expanded(child: Text('Refund Request', style: TextStyle(fontWeight: FontWeight.w900))), _status(r['status']?.toString() ?? 'Pending')]),
                      const SizedBox(height: 5),
                      Text('Refund Amount: ₹${r['requested_amount'] ?? '—'}'),
                      Text('Reason: ${r['reason'] ?? 'Not Provided'}'),
                      Text('Requested: ${r['created_at'] ?? '—'}'),
                      if (r['reviewed_at'] != null) Text('Reviewed: ${r['reviewed_at']}'),
                      if (r['admin_note'] != null && r['admin_note'].toString().trim().isNotEmpty) Text('Update: ${r['admin_note']}'),
                      const Text('View Only: The Customer Can Request A Refund Within 24 Hours After Delivery. Seller Approval Is Not Required. The Marketplace Handles Refund Processing.', style: TextStyle(fontSize: 12)),
                    ]),
                  ),
                  for (final r in orderReturns) Container(
                    width: double.infinity, margin: const EdgeInsets.only(bottom: 8), padding: const EdgeInsets.all(11),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainerHighest, borderRadius: BorderRadius.circular(10)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('Return • ${r['return_reference'] ?? 'Request'}', style: const TextStyle(fontWeight: FontWeight.w900)),
                      Text('Status: ${r['current_status'] ?? r['status'] ?? 'Pending'}'),
                      Text('Reason: ${r['return_reason'] ?? '—'}'),
                      Text('AWB: ${r['awb_code'] ?? 'Not Assigned'}'),
                      if (r['tracking_url'] != null) SelectableText('Tracking: ${r['tracking_url']}'),
                    ]),
                  ),
                ],
                Align(alignment: Alignment.centerRight, child: TextButton.icon(onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SellerOrderDetailsPage(fulfilment: f, sellerId: widget.sellerId))).then((_) => load()), icon: const Icon(Icons.open_in_new, size: 17), label: const Text('Full Details')))
              ]))));
          })),
  );
}

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
String _short(String v) => v.length > 8 ? v.substring(0, 8) : v;
String _address(Map a) => [a['address_line1'] ?? a['address'] ?? a['line1'], a['address_line2'] ?? a['line2'], a['landmark'], a['city'], a['district'], a['state'], a['pincode'] ?? a['postal_code']].where((v) => v != null && v.toString().trim().isNotEmpty).join(', ');
double _totalQty(List items) => items.fold<double>(0, (v, x) => v + ((_map(x)['quantity'] as num?)?.toDouble() ?? 0));
Widget _status(String value) => Container(padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5), decoration: BoxDecoration(color: Colors.green.withOpacity(.12), borderRadius: BorderRadius.circular(20)), child: Text(value.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800)));

class SellerOrderDetailsPage extends StatefulWidget {
  const SellerOrderDetailsPage({super.key, required this.fulfilment, required this.sellerId});
  final Map<String, dynamic> fulfilment;
  final String sellerId;
  @override State<SellerOrderDetailsPage> createState() => _SellerOrderDetailsPageState();
}

class _SellerOrderDetailsPageState extends State<SellerOrderDetailsPage> {
  final db = Supabase.instance.client;
  bool busy = false;
  List<Map<String, dynamic>> shipments = [];
  @override void initState() {
    super.initState();
    final order = _map(widget.fulfilment['orders']);
    final raw = order['shiprocket_shipments'];
    shipments = raw is List ? raw.map((x) => _map(x)).where((x) => x['seller_id']?.toString() == widget.sellerId).toList() : (_map(raw).isEmpty ? <Map<String, dynamic>>[] : [_map(raw)]);
  }

  Future<void> _openDocument(String? url, String label) async {
    if (url == null || url.trim().isEmpty) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$label Is Not Available Yet.')));
      return;
    }
    final uri = Uri.tryParse(url);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could Not Open $label.')));
    }
  }

  Future<void> _printInvoice() async {
    setState(() => busy = true);
    try {
      final seller = await db.from('seller_profiles')
          .select('id,seller_code,store_name,legal_business_name,billing_address,billing_city,billing_state,billing_pincode,gstin,gst_registered,state')
          .eq('id', widget.sellerId).single();
      final order = _map(widget.fulfilment['orders']);
      final allItems = order['order_items'] is List ? order['order_items'] as List : [];
      final items = allItems.map((x) => _map(x))
          .where((x) => x['seller_id']?.toString() == widget.sellerId).toList();
      if (items.isEmpty) throw Exception('No items belonging to this seller were found.');
      await printSellerInvoice(seller: Map<String, dynamic>.from(seller), order: order, items: items);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Invoice Could Not Be Generated: $e')),
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> _retryBooking() async {
    setState(() => busy = true);
    try {
      final response = await db.functions.invoke('shiprocket-api', body: {
        'action': 'create_shipment',
        'order_id': widget.fulfilment['order_id'].toString(),
        'seller_id': widget.sellerId,
      });
      if (response.status < 200 || response.status >= 300) throw Exception(_map(response.data)['error'] ?? 'Delivery Booking Failed');
      final data = _map(response.data);
      final rows = data['shipments'] is List ? data['shipments'] as List : [];
      if (rows.isEmpty) throw Exception('Delivery Service Did Not Return Shipment Details.');
      if (mounted) setState(() => shipments = rows.map((x) => _map(x)).where((x) => x['seller_id']?.toString() == widget.sellerId).toList());
      final pickupFailures = rows.whereType<Map>().where((x) => x['pickup_status'] == 'failed' || x['pickup_error'] != null).toList();
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
        pickupFailures.isEmpty ? 'AWB And Shipping Labels Are Ready. Confirm Pickup After Packing.' : 'Shipment Created. Pickup Needs Retry For ${pickupFailures.length} Parcel(s).',
      )));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Delivery Booking Failed: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  Future<void> _requestPickup() async {
    setState(() => busy = true);
    try {
      final response = await db.functions.invoke('shiprocket-api', body: {
        'action': 'request_pickup',
        'order_id': widget.fulfilment['order_id'].toString(),
        'seller_id': widget.sellerId,
      });
      if (response.status < 200 || response.status >= 300) throw Exception(_map(response.data)['error'] ?? 'Pickup Request Failed');
      final data = _map(response.data);
      final rows = data['shipments'] is List ? data['shipments'] as List : [];
      if (rows.isEmpty) throw Exception('Shipment Is Not Ready Yet.');
      final updatedRows = rows.map((x) => _map(x)).toList();
      if (mounted) setState(() => shipments = updatedRows);
      final failures = updatedRows.where((x) => x['error'] != null || x['pickup_status'] == 'failed' || x['pickup_error'] != null).toList();
      if (failures.isNotEmpty) {
        throw Exception('${failures.length} Parcel(s) Could Not Be Scheduled. Check Each Parcel Status And Retry.');
      }
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Pickup Requests Submitted For All Parcels.')));
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Pickup Request Failed: $e')));
    } finally { if (mounted) setState(() => busy = false); }
  }

  @override Widget build(BuildContext context) {
    final o = _map(widget.fulfilment['orders']), a = _map(o['delivery_address']), c = _map(o['customer']);
    final items = o['order_items'] is List ? o['order_items'] as List : [];
    final sellerItems = items.where((raw) => _map(raw)['seller_id']?.toString() == widget.sellerId).toList();
    final expectedParcels = sellerItems.fold<int>(0, (sum, raw) {
      final item = _map(raw);
      final quantity = (item['quantity'] as num?)?.toInt() ?? 0;
      final product = _map(item['products']);
      final packageType = product['shipping_package_type']?.toString() ?? 'separate_packages';
      return sum + (quantity > 0 ? (packageType == 'single_package' ? 1 : quantity) : 0);
    });
    final bookedKeys = shipments.where((x) =>
      x['shipment_id'] != null && x['shipment_id'].toString().isNotEmpty)
      .map((x) => '${x['order_item_id']}:${x['unit_index']}').toSet();
    final bookedParcels = bookedKeys.length;
    final allBooked = expectedParcels > 0 && bookedParcels >= expectedParcels;
    final allPickupScheduled = allBooked && shipments.isNotEmpty && shipments.every((x) =>
      x['pickup_status'] == 'scheduled' ||
      (x['pickup_status'] == null && (x['current_status']?.toString().toLowerCase().contains('pickup scheduled') ?? false)));
    final pickupFailed = shipments.any((x) => x['pickup_status'] == 'failed' || x['pickup_error'] != null);
    final id = widget.fulfilment['order_id'].toString();
    final orderStatus = (o['status'] ?? widget.fulfilment['status'] ?? '').toString().trim().toLowerCase();
    final isCancelled = orderStatus == 'cancelled' || orderStatus == 'canceled' || orderStatus.contains('cancelled') || orderStatus.contains('canceled');
    return Scaffold(appBar: AppBar(title: const Text('Order Details')), body: ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Order #${_short(id)}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
        Text('Order Date: ${o['created_at'] ?? '—'}'), Text('Order Status: ${isCancelled ? 'Order Cancelled' : (o['status'] ?? widget.fulfilment['status'] ?? 'Processing')}'),
        Text('Payment: ${o['payment_method'] ?? '—'} • ${o['payment_status'] ?? '—'}'),
        Text('Order Total: ₹${o['total_amount'] ?? o['subtotal'] ?? '—'}'),
      ]))),
      const SizedBox(height: 12), const Text('Customer Contact', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      Card(child: ListTile(leading: const Icon(Icons.person_outline), title: Text(c['full_name']?.toString() ?? a['name']?.toString() ?? 'Customer'), subtitle: Text('Mobile: ${c['phone'] ?? a['phone'] ?? 'Not Available'}\nEmail: ${c['email'] ?? a['email'] ?? 'Not Provided'}'), isThreeLine: true)),
      const SizedBox(height: 12), const Text('Complete Delivery Address', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(a['name']?.toString() ?? c['full_name']?.toString() ?? 'Customer', style: const TextStyle(fontWeight: FontWeight.w800)),
        SelectableText(_address(a)), Text('Mobile: ${a['phone'] ?? c['phone'] ?? 'Not Available'}'),
        if (c['email'] != null || a['email'] != null) Text('Email: ${c['email'] ?? a['email']}'),
        if (a['delivery_instructions'] != null) Text('Instructions: ${a['delivery_instructions']}'),
      ]))),
      const SizedBox(height: 12),
      SizedBox(width:double.infinity,child:OutlinedButton.icon(
        onPressed:busy?null:_printInvoice,
        icon:const Icon(Icons.picture_as_pdf_outlined),
        label:const Text('Generate Seller Invoice PDF'),
      )),
      const SizedBox(height: 12), const Text('Products Ordered', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
      for (final rawItem in items) if (rawItem is Map) _SellerOrderedProduct(item: _map(rawItem)),
      if (isCancelled) Card(color: Theme.of(context).colorScheme.errorContainer, child: const Padding(padding: EdgeInsets.all(14), child: Row(children: [Icon(Icons.cancel_outlined), SizedBox(width: 10), Expanded(child: Text('Order Cancelled. Parcel Pickup Is Not Required.', style: TextStyle(fontWeight: FontWeight.w800)))])))
      else Card(color: Theme.of(context).colorScheme.secondaryContainer, child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Product Packaging', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        Text('Parcels are created using each seller product listing choice. Single Package combines the ordered quantity; Separate Packages creates one parcel per unit. Parcels Booked: $bookedParcels / $expectedParcels'),
        const SizedBox(height: 8),
        for (final label in ['Check The Product Packaging Choice', 'Pack The Ordered Quantity As Selected', 'Match Every Parcel With Its Own Label']) Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Row(children: [const Icon(Icons.check_circle_outline, size: 18), const SizedBox(width: 8), Expanded(child: Text(label))])),
        const SizedBox(height: 10),
        SizedBox(width: double.infinity, child: FilledButton.icon(
          onPressed: busy || allPickupScheduled ? null : (allBooked ? _requestPickup : _retryBooking),
          icon: busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Icon(allPickupScheduled ? Icons.check_circle_outline : Icons.local_shipping_outlined),
          label: Text(busy ? 'Please Wait...' : (allPickupScheduled ? 'Pickup Requested For All Parcels' : (allBooked ? (pickupFailed ? 'Retry Failed Pickup' : 'Parcels Ready For Pickup') : 'Retry Missing Parcel Bookings'))),
        )),
      ]))),
      if (shipments.isNotEmpty) ...[
        const SizedBox(height: 12),
        const Text('Individual Parcels And Tracking', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
        for (final parcel in shipments) _SellerParcelCard(parcel: parcel, sellerDeliveryCharge: _sellerParcelCharge(parcel, o, widget.sellerId), onOpen: _openDocument),
      ],

    ]));
  }
}


double? _sellerParcelCharge(Map<String, dynamic> parcel, Map<String, dynamic> order, String sellerId) {
  final quote = _map(order['delivery_quote']);
  final rates = quote['rates'] is List ? quote['rates'] as List : const [];
  Map<String, dynamic>? rate;
  for (final raw in rates) {
    final candidate = _map(raw);
    if (candidate['seller_id']?.toString() == sellerId) { rate = candidate; break; }
  }
  if (rate == null) return null;
  final payer = (rate['delivery_payer'] ?? 'seller').toString().toLowerCase();
  if (payer == 'customer') return 0;
  final fullEstimate = (rate['estimated_charge'] as num?)?.toDouble();
  if (fullEstimate == null) return null;
  final rawCount = (rate['parcel_count'] as num?)?.toInt() ?? 1;
  final parcelCount = rawCount < 1 ? 1 : rawCount;
  final parcelEstimate = fullEstimate / parcelCount;
  if (payer != 'shared') return parcelEstimate;
  final split = _map(quote['delivery_cost_split']);
  final sellerPercent = (split['seller_percent'] as num?)?.toDouble() ?? 50;
  return parcelEstimate * sellerPercent / 100;
}

class _SellerParcelCard extends StatelessWidget {
  const _SellerParcelCard({required this.parcel, required this.sellerDeliveryCharge, required this.onOpen});
  final Map<String, dynamic> parcel;
  final double? sellerDeliveryCharge;
  final Future<void> Function(String?, String) onOpen;

  @override
  Widget build(BuildContext context) {
    final raw = _map(parcel['raw_tracking']);
    final package = _map(raw['package_details']);
    final invoice = _map(raw['invoice']);
    final invoiceUrl = invoice['invoice_url']?.toString() ?? invoice['url']?.toString();
    final label = parcel['parcel_label']?.toString() ?? 'Individual Product Parcel';
    return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label, style: const TextStyle(fontWeight: FontWeight.w900)),
      Text('AWB: ${parcel['awb_code'] ?? 'Pending'}'),
      Text('Courier: ${parcel['courier_name'] ?? 'Assigned By Delivery Service'}'),
      Text('Status: ${parcel['current_status'] ?? 'Shipment Created'}'),
      if ((parcel['units_per_parcel'] as num? ?? 1) > 1) Text('Units In This Parcel: ${parcel['units_per_parcel']}'),
      Text('Pickup: ${parcel['pickup_status'] == 'scheduled' ? 'Scheduled' : (parcel['pickup_status'] == 'failed' ? 'Needs Retry' : 'Pending')}'),
      if (parcel['pickup_error'] != null) Text('Pickup Issue: ${parcel['pickup_error']}', style: TextStyle(color: Theme.of(context).colorScheme.error)),
      if (sellerDeliveryCharge != null) Text('Your Delivery Contribution: ₹${sellerDeliveryCharge!.toStringAsFixed(2)}'),
      if (package.isNotEmpty) Text('Package: ${package['weight_kg']} Kg • ${package['length_cm']} × ${package['breadth_cm']} × ${package['height_cm']} Cm'),
      if (parcel['etd'] != null) Text('Estimated Delivery: ${parcel['etd']}'),
      const SizedBox(height: 8),
      if (invoiceUrl != null) SizedBox(width: double.infinity, child: OutlinedButton.icon(onPressed: () => onOpen(invoiceUrl, 'Invoice'), icon: const Icon(Icons.receipt_long_outlined), label: const Text('Invoice'))),
      Wrap(spacing: 8, runSpacing: 8, children: [
        if (parcel['label_url'] != null) OutlinedButton.icon(onPressed: () => onOpen(parcel['label_url']?.toString(), 'Shipping Label'), icon: const Icon(Icons.print_outlined), label: const Text('Label')),
        if (parcel['manifest_url'] != null) OutlinedButton.icon(onPressed: () => onOpen(parcel['manifest_url']?.toString(), 'Pickup Manifest'), icon: const Icon(Icons.description_outlined), label: const Text('Manifest')),
        if (parcel['tracking_url'] != null) OutlinedButton.icon(onPressed: () => onOpen(parcel['tracking_url']?.toString(), 'Tracking'), icon: const Icon(Icons.track_changes), label: const Text('Track')),
      ]),
    ])));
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
