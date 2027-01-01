import 'dart:async';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';
import 'image_metadata_stripper.dart';
import 'package:signature/signature.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'workly_theme.dart';

class DeliveryPartnerPage extends StatefulWidget {
  const DeliveryPartnerPage({super.key});
  @override
  State<DeliveryPartnerPage> createState() => _DeliveryPartnerPageState();
}

class _DeliveryPartnerPageState extends State<DeliveryPartnerPage> {
  final db = Supabase.instance.client;
  final name = TextEditingController(), phone = TextEditingController();
  final vehicle = TextEditingController(), area = TextEditingController();
  Map<String, dynamic>? profile;
  List<Map<String, dynamic>> jobs = [];
  bool loading = true, saving = false;
  String vehicleType = 'two_wheeler';
  StreamSubscription<Position>? locationSubscription;
  String? trackingAssignmentId;

  @override
  void initState() { super.initState(); load(); }
  @override
  void dispose() { locationSubscription?.cancel(); name.dispose(); phone.dispose(); vehicle.dispose(); area.dispose(); super.dispose(); }

  void note(String value) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value)));
  }

  Future<void> load() async {
    final user = db.auth.currentUser;
    if (user == null) { setState(() => loading = false); return; }
    setState(() => loading = true);
    try {
      final p = await db.from('delivery_partner_profiles').select().eq('user_id', user.id).maybeSingle();
      var rows = <Map<String, dynamic>>[];
      if (p != null && p['verification_status'] == 'approved') {
        rows = List<Map<String, dynamic>>.from(await db.from('delivery_assignments')
          .select('id,order_id,status,proof_note,delivery_proofs(id),orders(id,delivery_address,subtotal,created_at)')
          .eq('partner_id', p['id']).order('assigned_at', ascending: false));
      }
      if (!mounted) return;
      setState(() { profile = p; jobs = rows; loading = false; });
    } catch (e) {
      if (mounted) { setState(() => loading = false); note('Could not load delivery account: $e'); }
    }
  }

  Future<void> apply() async {
    if(saving)return;
    if (name.text.trim().isEmpty || !RegExp(r'^[6-9][0-9]{9}$').hasMatch(phone.text.trim())) {
      note('Enter your full name and valid 10-digit mobile number.'); return;
    }
    setState(() => saving = true);
    try {
      await db.from('delivery_partner_profiles').insert({
        'user_id': db.auth.currentUser!.id,
        'full_name': name.text.trim(), 'phone': phone.text.trim(),
        'vehicle_type': vehicleType, 'vehicle_number': vehicle.text.trim(),
        'service_area': area.text.trim(), 'verification_status': 'pending',
      });
      note('Delivery partner application submitted.');
      await load();
    } catch (e) { note('Application failed: $e'); }
    finally { if (mounted) setState(() => saving = false); }
  }

  Future<void> toggleTracking(Map<String, dynamic> job) async {
    final id = job['id'].toString();
    if (trackingAssignmentId == id) {
      await locationSubscription?.cancel();
      if (mounted) setState(() { locationSubscription = null; trackingAssignmentId = null; });
      note('Live tracking stopped.');
      return;
    }
    if (!await Geolocator.isLocationServiceEnabled()) { note('Please enable phone location.'); return; }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      note('Location permission is required for live delivery tracking.'); return;
    }
    await locationSubscription?.cancel();
    final partnerId = profile!['id'].toString();
    final stream = Geolocator.getPositionStream(locationSettings: const LocationSettings(
      accuracy: LocationAccuracy.high, distanceFilter: 10,
    ));
    final subscription = stream.listen((position) async {
      try {
        await db.from('delivery_location_updates').insert({
          'assignment_id': id, 'partner_id': partnerId,
          'latitude': position.latitude, 'longitude': position.longitude,
          'accuracy_m': position.accuracy, 'recorded_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (e) { note('Location update failed: $e'); }
    }, onError: (e) => note('Location stream error: $e'));
    if (mounted) setState(() { locationSubscription = subscription; trackingAssignmentId = id; });
    note('Live tracking started while this page stays active.');
  }

  Future<void> captureDeliveryProof(Map<String, dynamic> job) async {
    if(saving)return;
    setState(()=>saving=true);
    try {
    final photo = await ImagePicker().pickImage(source: ImageSource.camera, imageQuality: 82, requestFullMetadata: false);
    if (photo == null) return;
    final recipient = TextEditingController();
    final noteController = TextEditingController();
    final signature = SignatureController(penStrokeWidth: 3, penColor: Colors.black, exportBackgroundColor: Colors.white);
    try {
      final accepted = await showDialog<bool>(context: context, builder: (ctx) => AlertDialog(
        title: const Text('Delivery proof'),
        content: SizedBox(width: 420, child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text('Photo captured: ${photo.name}'),
          TextField(controller: recipient, decoration: const InputDecoration(labelText: 'Recipient full name')),
          TextField(controller: noteController, decoration: const InputDecoration(labelText: 'Delivery note (optional)')),
          const SizedBox(height: 12),
          const Align(alignment: AlignmentDirectional.centerStart, child: Text('Recipient signature')),
          Container(height: 150, decoration: BoxDecoration(border: Border.all(color: Colors.black26), borderRadius: BorderRadius.circular(8)),
            child: Signature(controller: signature, backgroundColor: Colors.white)),
          TextButton(onPressed: signature.clear, child: const Text('Clear signature')),
        ]))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Save proof')),
        ],
      ));
      if (accepted != true) return;
      if (recipient.text.trim().isEmpty || signature.isEmpty) { note('Recipient name and signature are required.'); return; }
      final signatureBytes = await signature.toPngBytes();
      if (signatureBytes == null) { note('Could not capture signature.'); return; }
      final assignmentId = job['id'].toString();
      final cleanPhoto = sanitizeImageForUpload(await photo.readAsBytes(), quality: 82);
      final photoPath = '$assignmentId/delivery-${DateTime.now().millisecondsSinceEpoch}.${cleanPhoto.extension}';
      final signaturePath = '$assignmentId/signature-${DateTime.now().millisecondsSinceEpoch}.png';
      await db.storage.from('delivery-proofs').uploadBinary(photoPath, cleanPhoto.bytes,
        fileOptions: FileOptions(contentType: cleanPhoto.contentType));
      await db.storage.from('delivery-proofs').uploadBinary(signaturePath, signatureBytes,
        fileOptions: const FileOptions(contentType: 'image/png'));
      await db.from('delivery_proofs').insert({
        'assignment_id': assignmentId, 'order_id': job['order_id'],
        'partner_id': profile!['id'], 'recipient_name': recipient.text.trim(),
        'photo_path': photoPath, 'signature_path': signaturePath,
        'note': noteController.text.trim(),
      });
      note('Delivery proof saved. You can now mark the order delivered.');
      await load();
    } catch (e) { note('Proof upload failed: $e'); }
    finally { recipient.dispose(); noteController.dispose(); signature.dispose(); }
    } finally { if(mounted)setState(()=>saving=false); }
  }

  Future<void> updateJob(String id, String status) async {
    if(saving)return;
    setState(() => saving = true);
    try {
      await db.rpc('update_delivery_assignment', params: {
        'p_assignment_id': id, 'p_status': status,
        'p_proof_note': status == 'delivered' ? 'Delivery completed' : null,
      });
      note('Delivery status updated: $status');
      await load();
    } catch (e) { note('Status update failed: $e'); }
    finally { if (mounted) setState(() => saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (db.auth.currentUser == null) return Scaffold(appBar: AppBar(title: const Text('Delivery Partner')), body: const Center(child: Text('Sign in first to apply.')));
    if (loading) return Scaffold(appBar: AppBar(title: const Text('Delivery Partner')), body: const Center(child: CircularProgressIndicator()));
    if (profile == null) return Scaffold(appBar: AppBar(title: const Text('Join as delivery partner')), body: ListView(padding: const EdgeInsets.all(WorklySpace.x4), keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag, children: [
      const Text('Deliver with Workly Mart', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w900)),
      const Text('Submit your details. Admin approval is required before you can receive orders.'),
      const SizedBox(height: 16),
      TextField(controller: name, decoration: const InputDecoration(labelText: 'Full name', border: OutlineInputBorder())),
      const SizedBox(height: 10),
      TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: '10-digit mobile number', border: OutlineInputBorder())),
      const SizedBox(height: 10),
      DropdownButtonFormField<String>(value: vehicleType, decoration: const InputDecoration(labelText: 'Vehicle type', border: OutlineInputBorder()),
        items: const [DropdownMenuItem(value: 'two_wheeler', child: Text('Two wheeler')), DropdownMenuItem(value: 'three_wheeler', child: Text('Three wheeler')), DropdownMenuItem(value: 'four_wheeler', child: Text('Four wheeler'))],
        onChanged: (v) => setState(() => vehicleType = v ?? 'two_wheeler')),
      const SizedBox(height: 10),
      TextField(controller: vehicle, decoration: const InputDecoration(labelText: 'Vehicle number (optional)', border: OutlineInputBorder())),
      const SizedBox(height: 10),
      TextField(controller: area, decoration: const InputDecoration(labelText: 'Service area / district', border: OutlineInputBorder())),
      const SizedBox(height: 16),
      FilledButton(onPressed: saving ? null : apply, child: Text(saving ? 'Submitting...' : 'Submit application')),
    ]));
    if (profile!['verification_status'] != 'approved') return Scaffold(appBar: AppBar(title: const Text('Delivery Partner')), body: Center(child: Padding(
      padding: const EdgeInsets.all(WorklySpace.x6), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.hourglass_top, size: 52, color: Theme.of(context).colorScheme.tertiary),
        const SizedBox(height: 12),
        Text(profile!['verification_status'] == 'rejected' ? 'Application rejected' : 'Approval pending', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
        const SizedBox(height: 8),
        const Text('Your delivery account becomes active after admin verification.', textAlign: TextAlign.center),
        OutlinedButton.icon(onPressed: load, icon: const Icon(Icons.refresh), label: const Text('Refresh status')),
      ]),
    )));
    return Scaffold(appBar: AppBar(title: const Text('Delivery Partner'), actions: [IconButton(onPressed: load, tooltip: 'Refresh', icon: const WorklyIcon(Icons.refresh))]),
      body: RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(WorklySpace.x4), children: [
        Card(child: ListTile(leading: const CircleAvatar(child: Icon(Icons.delivery_dining)), title: Text(profile!['full_name'].toString()), subtitle: Text('Approved • ${profile!['service_area'] ?? 'Service area not set'}'))),
        const SizedBox(height: 14),
        const Text('My deliveries', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w900)),
        if (jobs.isEmpty) const ListTile(title: Text('No deliveries assigned yet')),
        ...jobs.map((job) {
          final order = job['orders'] is Map ? job['orders'] as Map : <String, dynamic>{};
          final address = order['delivery_address'] is Map ? order['delivery_address'] as Map : <String, dynamic>{};
          final status = job['status'].toString();
          final next = switch (status) {
            'assigned' => 'picked_up',
            'picked_up' => 'out_for_delivery',
            'out_for_delivery' => 'delivered',
            _ => null,
          };
          return Card(child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Order #${job['order_id'].toString().substring(0, 8)}', style: const TextStyle(fontWeight: FontWeight.w900)),
            const SizedBox(height: 6),
            Text('${address['name'] ?? 'Customer'} • ${address['phone'] ?? ''}'),
            Text('${address['address'] ?? ''}, ${address['district'] ?? ''}, ${address['state'] ?? ''} - ${address['pincode'] ?? ''}'),
            Text('COD total: ₹${order['subtotal'] ?? 0}'),
            const SizedBox(height: 8),
            Row(children: [
              Expanded(child: Text(status.replaceAll('_', ' ').toUpperCase(), style: const TextStyle(fontWeight: FontWeight.w800))),
              if (next != null && next != 'delivered') FilledButton.tonal(onPressed: saving ? null : () => updateJob(job['id'].toString(), next), child: Text(next == 'picked_up' ? 'Picked up' : 'Out for delivery')),
              if (status == 'out_for_delivery') FilledButton.tonal(
                onPressed: saving ? null : () => captureDeliveryProof(job),
                child: Text((job['delivery_proofs'] as List? ?? []).isNotEmpty ? 'Proof saved' : 'Add proof'),
              ),
              if (next == 'delivered') FilledButton.tonal(
                onPressed: saving || (job['delivery_proofs'] as List? ?? []).isEmpty ? null : () => updateJob(job['id'].toString(), 'delivered'),
                child: const Text('Delivered'),
              ),
            ]),
            if (status == 'assigned' || status == 'picked_up' || status == 'out_for_delivery')
              Align(alignment: AlignmentDirectional.centerEnd, child: TextButton.icon(
                onPressed: () => toggleTracking(job),
                icon: Icon(trackingAssignmentId == job['id'].toString() ? Icons.location_off : Icons.my_location),
                label: Text(trackingAssignmentId == job['id'].toString() ? 'Stop live tracking' : 'Start live tracking'),
              )),
          ])));
        }),
      ])),
    );
  }
}

class FarmDispatchAdminPage extends StatefulWidget {
  const FarmDispatchAdminPage({super.key, this.embedded = false});
  final bool embedded;
  @override
  State<FarmDispatchAdminPage> createState() => _FarmDispatchAdminPageState();
}

class _FarmDispatchAdminPageState extends State<FarmDispatchAdminPage> {
  final db = Supabase.instance.client;
  List<Map<String, dynamic>> partners = [], pending = [], readyOrders = [], assignments = [];
  Map<String, String> selected = {};
  bool loading = true, saving = false;

  @override
  void initState() { super.initState(); load(); }
  void note(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }

  Future<void> load() async {
    setState(() => loading = true);
    try {
      final p = List<Map<String, dynamic>>.from(await db.from('delivery_partner_profiles').select().eq('verification_status', 'approved').order('full_name'));
      final q = List<Map<String, dynamic>>.from(await db.from('delivery_partner_profiles').select().eq('verification_status', 'pending').order('created_at'));
      final o = List<Map<String, dynamic>>.from(await db.from('orders').select('id,subtotal,created_at,delivery_address,seller_order_fulfillments(status)').order('created_at'));
      final a = List<Map<String, dynamic>>.from(await db.from('delivery_assignments').select('id,order_id,status,proof_note,delivery_partner_profiles(full_name,phone)').order('assigned_at', ascending: false));
      final ready = o.where((order) {
        final parts = order['seller_order_fulfillments'] is List ? order['seller_order_fulfillments'] as List : <dynamic>[];
        return parts.isNotEmpty && parts.every((part) => part is Map && ['shipped','delivered'].contains(part['status']));
      }).toList();
      if (!mounted) return;
      setState(() { partners = p; pending = q; readyOrders = ready; assignments = a; loading = false; });
    } catch (e) { if (mounted) { setState(() => loading = false); note('Admin dispatch load failed: $e'); } }
  }

  Future<void> review(String id, String status) async {
    setState(() => saving = true);
    try { await db.rpc('admin_review_delivery_partner', params: {'p_partner_id': id, 'p_status': status}); note('Application $status'); await load(); }
    catch (e) { note('Review failed: $e'); }
    finally { if (mounted) setState(() => saving = false); }
  }

  Future<void> assign(String orderId) async {
    final partnerId = selected[orderId];
    if (partnerId == null) { note('Select an approved delivery partner first.'); return; }
    setState(() => saving = true);
    try { await db.rpc('admin_assign_delivery_partner', params: {'p_order_id': orderId, 'p_partner_id': partnerId}); note('Delivery partner assigned.'); await load(); }
    catch (e) { note('Assignment failed: $e'); }
    finally { if (mounted) setState(() => saving = false); }
  }

  @override
  Widget build(BuildContext context) {
    if (loading) return widget.embedded
        ? const SizedBox(height:180,child:Center(child:CircularProgressIndicator()))
        : Scaffold(appBar: AppBar(title: const Text('Dispatch management')), body: const Center(child: CircularProgressIndicator()));
    final content = RefreshIndicator(onRefresh: load, child: ListView(padding: const EdgeInsets.all(WorklySpace.x4), children: [
        const Text('Delivery partner applications', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        if (pending.isEmpty) const ListTile(title: Text('No pending applications')),
        ...pending.map((p) => Card(child: ListTile(
          title: Text(p['full_name'].toString()),
          subtitle: Text('${p['phone']} • ${p['vehicle_type']} • ${p['service_area'] ?? ''}'),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(onPressed: saving ? null : () => review(p['id'].toString(), 'approved'), icon: Icon(Icons.check_circle, color: Theme.of(context).colorScheme.primary)),
            IconButton(onPressed: saving ? null : () => review(p['id'].toString(), 'rejected'), icon: Icon(Icons.cancel, color: Theme.of(context).colorScheme.error)),
          ]),
        ))),
        const SizedBox(height: 20),
        const Text('Orders ready for dispatch', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        const Text('Only orders where every seller has marked the items shipped are assignable.'),
        if (readyOrders.isEmpty) const ListTile(title: Text('No orders ready for dispatch')),
        ...readyOrders.map((o) {
          final id = o['id'].toString();
          final address = o['delivery_address'] is Map ? o['delivery_address'] as Map : <String, dynamic>{};
          Map<String, dynamic>? assigned;
          for (final candidate in assignments) { if (candidate['order_id'] == id) { assigned = candidate; break; } }
          String? assignedPartnerId;
          if (assigned != null) {
            for (final partner in partners) {
              if (partner['full_name'] == ((assigned['delivery_partner_profiles'] as Map?)?['full_name'])) { assignedPartnerId = partner['id'].toString(); break; }
            }
          }
          return Card(child: Padding(padding: const EdgeInsets.all(WorklySpace.x3), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Order #${id.substring(0, 8)} • ₹${o['subtotal']}', style: const TextStyle(fontWeight: FontWeight.w900)),
            Text('${address['name'] ?? 'Customer'} • ${address['district'] ?? ''}, ${address['state'] ?? ''}'),
            if (assigned != null) Text('Current: ${(assigned['delivery_partner_profiles'] as Map?)?['full_name'] ?? 'Partner'} • ${assigned['status']}'),
            if (partners.isEmpty) const Text('Approve a delivery partner before assigning.'),
            if (partners.isNotEmpty) DropdownButtonFormField<String>(
              value: selected[id] ?? assignedPartnerId,
              decoration: const InputDecoration(labelText: 'Assign delivery partner'),
              items: partners.map((p) => DropdownMenuItem(value: p['id'].toString(), child: Text(p['full_name'].toString()))).toList(),
              onChanged: (v) => setState(() { if (v != null) selected[id] = v; }),
            ),
            Align(alignment: AlignmentDirectional.centerEnd, child: FilledButton.tonal(onPressed: saving || partners.isEmpty ? null : () => assign(id), child: const Text('Save assignment'))),
          ])));
        }),
        const SizedBox(height: 20),
        const Text('Dispatch status', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        ...assignments.map((a) => ListTile(
          leading: const Icon(Icons.local_shipping_outlined),
          title: Text('Order #${a['order_id'].toString().substring(0, 8)}'),
          subtitle: Text('${(a['delivery_partner_profiles'] as Map?)?['full_name'] ?? 'Partner'} • ${a['status'].toString().replaceAll('_',' ')}${a['proof_note']==null?'':' • ${a['proof_note']}'}'),
        )),
      ]));
    if (widget.embedded) return content;
    return Scaffold(
      appBar: AppBar(title: const Text('Dispatch management'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
      body: content,
    );
  }
}