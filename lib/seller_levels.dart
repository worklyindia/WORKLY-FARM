import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SellerLevelPage extends StatefulWidget {
  const SellerLevelPage({super.key, required this.sellerId, this.storeName, this.logoUrl});
  final String sellerId;
  final String? storeName;
  final String? logoUrl;
  @override State<SellerLevelPage> createState() => _SellerLevelPageState();
}
class _SellerLevelPageState extends State<SellerLevelPage> {
  Map<String,dynamic>? stats;
  Map<String,dynamic>? protection;
  bool loading = true;
  String? error;
  @override void initState() { super.initState(); load(); }
  Future<void> load() async {
    try {
      final result = await Supabase.instance.client.rpc('get_seller_level_stats', params: {'p_seller_id': widget.sellerId});
      Map<String,dynamic>? protectionResult;
      try { final p = await Supabase.instance.client.rpc('get_seller_protection_status', params: {'p_seller_id': widget.sellerId}); if (p is Map) protectionResult = Map<String,dynamic>.from(p); } catch (_) { }
      if (!mounted) return;
      setState(() { stats = result is Map ? Map<String,dynamic>.from(result) : null; protection = protectionResult; loading = false; error = null; });
    } catch (_) {
      if (mounted) setState(() { loading = false; error = 'Seller Performance Is Temporarily Unavailable.'; });
    }
  }
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Seller Performance'), actions: [IconButton(onPressed: load, icon: const Icon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator()) :
      error != null ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: load, child: const Text('Try Again'))]))) :
      stats == null ? const Center(child: Text('Seller Performance Is Not Available.')) :
      _SellerPerformanceContent(stats: stats!, protection: protection, storeName: widget.storeName, logoUrl: widget.logoUrl),
  );
}

class SellerLevelInlineCard extends StatefulWidget {
  const SellerLevelInlineCard({super.key, required this.sellerId, this.storeName, this.logoUrl});
  final String sellerId;
  final String? storeName;
  final String? logoUrl;
  @override State<SellerLevelInlineCard> createState() => _SellerLevelInlineCardState();
}
class _SellerLevelInlineCardState extends State<SellerLevelInlineCard> {
  Map<String,dynamic>? stats;
  bool loading = true;
  @override void initState() { super.initState(); _load(); }
  Future<void> _load() async {
    try {
      final result = await Supabase.instance.client.rpc('get_seller_level_stats', params: {'p_seller_id': widget.sellerId});
      if (mounted) setState(() { stats = result is Map ? Map<String,dynamic>.from(result) : null; loading = false; });
    } catch (_) { if (mounted) setState(() => loading = false); }
  }
  @override Widget build(BuildContext context) {
    if (loading || stats == null) return const SizedBox.shrink();
    return Card(child: InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => SellerLevelPage(sellerId: widget.sellerId, storeName: widget.storeName, logoUrl: widget.logoUrl))),
      child: Padding(padding: const EdgeInsets.all(14), child: Row(children: [
        const Icon(Icons.workspace_premium, color: Color(0xFFB58A36), size: 28),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text((stats!['current_level'] ?? 'New Seller').toString(), style: const TextStyle(fontWeight: FontWeight.w900)),
          Text('Seller Performance • ${_n(stats!['delivered_orders'])} Delivered Orders', style: Theme.of(context).textTheme.bodySmall),
        ])),
        const Icon(Icons.chevron_right),
      ])),
    ));
  }
}

class _SellerPerformanceContent extends StatelessWidget {
  const _SellerPerformanceContent({required this.stats, this.protection, this.storeName, this.logoUrl});
  final Map<String,dynamic> stats;
  final Map<String,dynamic>? protection;
  final String? storeName;
  final String? logoUrl;
  int _n(dynamic v) => (v as num?)?.toInt() ?? 0;
  double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
  String _pct(dynamic v) => '${_d(v).toStringAsFixed(1)}%';
  @override Widget build(BuildContext context) {
    final level = (stats['current_level'] ?? 'New Seller').toString();
    final next = (stats['next_level'] ?? 'Bronze Seller').toString();
    final progress = (_d(stats['level_progress']) / 100).clamp(0.0, 1.0);
    final since = DateTime.tryParse((stats['seller_since'] ?? '').toString());
    final req = stats['quality_requirements'] is Map ? Map<String,dynamic>.from(stats['quality_requirements']) : <String,dynamic>{};
    final qualityMet = _d(stats['verified_seller_fault_rate']) <= _d(req['max_verified_seller_fault_rate']) &&
      (_n(stats['review_count']) > 0 && _d(stats['average_rating']) >= _d(req['min_rating']));
    final metrics = <(String,String,IconData)>[
      ('Total Orders', _n(stats['total_orders']).toString(), Icons.shopping_bag_outlined),
      ('Delivered Orders', _n(stats['delivered_orders']).toString(), Icons.task_alt),
      ('Cancelled Orders', _n(stats['cancelled_orders']).toString(), Icons.cancel_outlined),
      ('Refund Requests', _n(stats['refund_requests']).toString(), Icons.assignment_return_outlined),
      ('Refund Request Rate', _pct(stats['refund_rate']), Icons.assignment_return_outlined),
      ('Verified Seller Fault Rate', _pct(stats['verified_seller_fault_rate']), Icons.verified_user_outlined),
      ('Order Completion Rate', _pct(stats['completion_rate']), Icons.check_circle_outline),
      ('On-Time Delivery', _pct(stats['on_time_delivery_rate']), Icons.local_shipping_outlined),
      ('Customer Rating', _n(stats['review_count']) == 0 ? 'No Reviews' : '${_d(stats['average_rating']).toStringAsFixed(1)} / 5', Icons.star_outline),
      ('Total Reviews', _n(stats['review_count']).toString(), Icons.rate_review_outlined),
      ('Listed Products', _n(stats['product_count']).toString(), Icons.inventory_2_outlined),
      ('Seller Since', since == null ? 'Not Available' : '${since.day.toString().padLeft(2,'0')}/${since.month.toString().padLeft(2,'0')}/${since.year}', Icons.calendar_month_outlined),
    ];
    return ListView(padding: const EdgeInsets.all(16), children: [
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
        Row(children: [
          CircleAvatar(radius: 27, backgroundImage: (logoUrl?.isNotEmpty ?? false) ? NetworkImage(logoUrl!) : null, child: (logoUrl?.isNotEmpty ?? false) ? null : const Icon(Icons.storefront)),
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(storeName ?? 'Workly Mart Seller', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const Text('Seller Level', style: TextStyle(color: Colors.grey)),
          ])),
        ]),
        const SizedBox(height: 18),
        Text(level, style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w900)),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(20), child: LinearProgressIndicator(value: progress, minHeight: 10)),
        const SizedBox(height: 8),
        Text(level == 'Diamond Seller' ? 'Top Seller Level Achieved' : '${_pct(stats['level_progress'])} Progress To $next', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Text('Next Level: $next • ${_n(stats['next_level_orders'])} Delivered Orders Required', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(qualityMet ? 'Service Quality Requirements Are On Track.' : 'Maintain Verified Service Quality And Customer Ratings To Unlock The Next Level.', textAlign: TextAlign.center, style: Theme.of(context).textTheme.bodySmall),
      ]))),
      const SizedBox(height: 12),
      Card(child: ListTile(leading: Icon(protection?['new_order_intake_restricted']==true ? Icons.lock_outline : Icons.verified_user_outlined, color: protection?['new_order_intake_restricted']==true ? Colors.orange : Colors.green), title: Text(protection?['new_order_intake_restricted']==true ? 'New Order Intake Temporarily Limited' : 'Seller Protection Active', style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(protection==null ? 'Protection Status Could Not Be Loaded.' : protection!['new_order_intake_restricted']==true ? '${_n(protection!['verified_events_90d'])} Verified Seller Issues In 90 Days. Complete ${((protection!['recovery_deliveries_required'] as num? ?? 5).toInt()-(protection!['successful_deliveries_after_last_event'] as num? ?? 0).toInt()).clamp(0,5)} Successful Deliveries To Restore New Order Intake.' : 'No Active New Order Restriction. Verified Seller Issues Only; Customer Refund Requests Alone Do Not Penalize You.'))),
      const SizedBox(height: 10),
      const Text('Performance Overview', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: metrics.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.65),
        itemBuilder: (context, i) { final m = metrics[i]; return Card(child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(m.$3, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 7),
          Text(m.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          Text(m.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ]))); }),
      const SizedBox(height: 14),
      const Text('Level Requirements', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _levelRow('Bronze Seller', '10 Delivered Orders • Verified Seller Fault Rate ≤ 10% • Rating ≥ 3.5'),
      _levelRow('Silver Seller', '30 Delivered Orders • Verified Seller Fault Rate ≤ 8% • Rating ≥ 3.8'),
      _levelRow('Gold Seller', '100 Delivered Orders • Verified Seller Fault Rate ≤ 6% • Rating ≥ 4.0'),
      _levelRow('Platinum Seller', '300 Delivered Orders • Verified Seller Fault Rate ≤ 4% • Rating ≥ 4.3'),
      _levelRow('Diamond Seller', '750 Delivered Orders • Verified Seller Fault Rate ≤ 2% • Rating ≥ 4.6'),
      const SizedBox(height: 12),
      const Text('How To Reach The Next Level', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const SizedBox(height: 8),
      const Text('Complete Orders On Time, Keep Product Quality Consistent, Reduce Avoidable Cancellations And Refund Requests, And Maintain Strong Verified-Purchase Ratings.'),
      const SizedBox(height: 8),
      const Text('Refund And Return Requests Are Displayed Separately And Do Not Alone Reduce Seller Level. Only Admin-Verified Seller-Fault Events Affect The Fault Rate. On-Time Delivery Uses Only Shipments With Both Delivery Time And Estimated Delivery Time Recorded.', style: TextStyle(fontSize: 11, color: Colors.grey)),
    ]);
  }
  Widget _levelRow(String name, String rule) => Card(child: ListTile(leading: const Icon(Icons.workspace_premium_outlined), title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(rule)));
}
int _n(dynamic v) => (v as num?)?.toInt() ?? 0;
