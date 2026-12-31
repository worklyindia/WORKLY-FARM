import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'workly_theme.dart';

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
    appBar: AppBar(title: const Text('Performance'), actions: [IconButton(tooltip: 'Seller Level Guide', onPressed: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SellerLevelGuidePage())), icon: const Icon(Icons.info_outline)), IconButton(onPressed: load, tooltip: 'Refresh', icon: const WorklyIcon(Icons.refresh))]),
    body: loading ? const Center(child: CircularProgressIndicator()) :
      error != null ? Center(child: Padding(padding: const EdgeInsets.all(WorklySpace.x6), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12), OutlinedButton(onPressed: load, child: const Text('Try Again'))]))) :
      stats == null ? const Center(child: Text('Performance data unavailable.')) :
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
    final level = (stats!['current_level'] ?? 'New Seller').toString();
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium, color: Theme.of(context).colorScheme.tertiary, size: 16),
          const SizedBox(width: 5),
          Text('Seller Level', style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(width: 5),
          Text('• $level', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
        ],
      ),
    );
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
      ('Refund Rate', _pct(stats['refund_rate']), Icons.assignment_return_outlined),
      ('Verified Fault Rate', _pct(stats['verified_seller_fault_rate']), Icons.verified_user_outlined),
      ('Completion Rate', _pct(stats['completion_rate']), Icons.check_circle_outline),
      ('On-Time Delivery', _pct(stats['on_time_delivery_rate']), Icons.local_shipping_outlined),
      ('Total Reviews', _n(stats['review_count']).toString(), Icons.rate_review_outlined),
      ('Listed Products', _n(stats['product_count']).toString(), Icons.inventory_2_outlined),
    ];
    return ListView(padding: const EdgeInsets.all(WorklySpace.x4), children: [
      Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(children: [
        Icon(Icons.storefront, size: 42, color: Theme.of(context).colorScheme.primary),
        const SizedBox(height: 10),
        Container(padding:const EdgeInsets.symmetric(horizontal:22,vertical:12),decoration:BoxDecoration(color:Theme.of(context).colorScheme.primaryContainer,borderRadius:BorderRadius.circular(28),border:Border.all(color:Theme.of(context).colorScheme.primary,width:1.5)),child:Row(mainAxisSize:MainAxisSize.min,children:[Icon(Icons.storefront,color:Theme.of(context).colorScheme.onPrimaryContainer),const SizedBox(width:8),Text(level,style:TextStyle(fontSize:22,fontWeight:FontWeight.w900,color:Theme.of(context).colorScheme.onPrimaryContainer))])),
        const SizedBox(height: 10),
        ClipRRect(borderRadius: BorderRadius.circular(WorklyRadius.featured), child: LinearProgressIndicator(value: progress, minHeight: 10)),
        const SizedBox(height: 8),
        Text(level == 'Diamond Seller' ? 'Top Seller Level Achieved' : '${_pct(stats['level_progress'])} Progress To $next', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerStart, child: Text('Next level: $next • ${_n(stats['next_level_orders'])} more delivered orders', textAlign: TextAlign.start, style: const TextStyle(fontWeight: FontWeight.w700))),
        const SizedBox(height: 8),
        Align(alignment: AlignmentDirectional.centerStart, child: Text(qualityMet ? 'Service Quality Requirements Are On Track.' : 'Maintain Verified Service Quality And Customer Ratings To Unlock The Next Level.', textAlign: TextAlign.start, style: Theme.of(context).textTheme.bodySmall)),
      ]))),
      const SizedBox(height: 12),
      Builder(builder: (context) {
        final restricted = protection?['new_order_intake_restricted'] == true;
        final unavailable = protection == null;
        final color = unavailable ? Theme.of(context).colorScheme.secondary : restricted ? Theme.of(context).colorScheme.error : (Theme.of(context).brightness==Brightness.dark?WorklyColors.darkSuccess:WorklyColors.lightSuccess);
        final remaining = protection == null ? 0 : ((protection!['recovery_deliveries_required'] as num? ?? 5).toInt() - (protection!['successful_deliveries_after_last_event'] as num? ?? 0).toInt()).clamp(0, 5);
        final message = unavailable
            ? 'Protection Status Could Not Be Loaded. Refresh To Try Again.'
            : restricted
                ? 'Reason: ${_n(protection!['verified_events_90d'])} Verified Issues In 90 Days. Fix: Complete $remaining Successful Deliveries, Dispatch On Time, And Send Correct Products.'
                : 'No Active Restriction. Keep Dispatch And Product Quality Consistent.';
        return Card(
          color: color.withValues(alpha: 0.10),
          child: ListTile(
            leading: Icon(unavailable ? Icons.help_outline : restricted ? Icons.gpp_bad_outlined : Icons.verified_user_outlined, color: color, size: 30),
            title: Text(unavailable ? 'Status Unavailable' : restricted ? 'Status: Restricted' : 'Status: Normal', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
            subtitle: Text(message),
          ),
        );
      }),
      const SizedBox(height: 10),
      const Text('Performance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      const SizedBox(height: 10),
      GridView.builder(shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), itemCount: metrics.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 2, crossAxisSpacing: 10, mainAxisSpacing: 10, childAspectRatio: 1.65),
        itemBuilder: (context, i) { final m = metrics[i]; return Card(child: Padding(padding: const EdgeInsets.all(WorklySpace.x3), child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(m.$3, color: Theme.of(context).colorScheme.primary), const SizedBox(height: 7),
          Text(m.$2, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          Text(m.$1, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
        ]))); }),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.65,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          Card(child: Padding(padding: const EdgeInsets.all(WorklySpace.x3), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.star_outline, color: Theme.of(context).colorScheme.primary),
              const SizedBox(height: 7),
              Text(_n(stats['review_count']) == 0 ? 'No Reviews' : '${_d(stats['average_rating']).toStringAsFixed(1)} / 5', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              Text('Customer Rating', maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
            ],
          ))),
          Card(child: Padding(padding: const EdgeInsets.all(WorklySpace.x3), child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.calendar_month_outlined),
              const SizedBox(height: 7),
              Text(since == null ? 'Not Available' : '${since.day.toString().padLeft(2,'0')}/${since.month.toString().padLeft(2,'0')}/${since.year}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              Text('Seller Since', maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
            ],
          ))),
        ],
      ),
      const SizedBox(height: 14),
    ]);
  }
}


class SellerLevelGuidePage extends StatelessWidget {
  const SellerLevelGuidePage({super.key});
  static const Color green = Color(0xFF65C995);
  @override Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Seller Level Guide')),
    body: ListView(padding: const EdgeInsets.all(WorklySpace.x4), children: [
      Card(child: Padding(padding: const EdgeInsets.all(WorklySpace.x4), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: const [
        Text('How seller levels work', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
        SizedBox(height: 8), Text('Your level is recalculated from completed deliveries, verified seller-fault rate and customer product ratings. Levels recognise consistent service quality. There is no fixed calendar waiting period; you qualify when all requirements are met.'),
      ]))),
      const SizedBox(height: 14), const Text('Seller levels', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _tier('New Seller', 'Starting level before the Bronze requirements are met.', Icons.storefront_outlined),
      _tier('Bronze Seller', '10 Delivered Orders • 3.5/5 Minimum Rating • Verified Seller-Fault Rate Up To 10%.', Icons.workspace_premium_outlined),
      _tier('Silver Seller', '30 Delivered Orders • 3.8/5 Minimum Rating • Verified Seller-Fault Rate Up To 8%.', Icons.workspace_premium_outlined),
      _tier('Gold Seller', '100 Delivered Orders • 4.0/5 Minimum Rating • Verified Seller-Fault Rate Up To 6%.', Icons.workspace_premium_outlined),
      _tier('Platinum Seller', '300 Delivered Orders • 4.3/5 Minimum Rating • Verified Seller-Fault Rate Up To 4%.', Icons.workspace_premium_outlined),
      _tier('Diamond Seller', '750 Delivered Orders • 4.6/5 Minimum Rating • Verified Seller-Fault Rate Up To 2%.', Icons.diamond_outlined),
      const SizedBox(height: 14), const Text('Level benefits', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('Seller Badge', 'Shows your earned level as a trust and service-quality signal on supported seller and product surfaces.'),
      _note('Performance Tracking', 'Helps you monitor completed orders, ratings, verified faults, refunds and delivery performance in one place.'),
      const SizedBox(height: 14), const Text('When your level can drop', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('Verified Seller Faults', 'Wrong item, confirmed quality failure or failure to dispatch can raise your verified fault rate. If it crosses your current tier limit, your level can be recalculated lower.'),
      _note('Lower Customer Rating', 'If your average product rating falls below the minimum for your tier, you may no longer qualify for that tier.'),
      _note('Recalculation', 'The level is based on current qualifying totals and quality measures. A level is not permanently locked once earned.'),
      const SizedBox(height: 14), const Text('Improve your level', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
      _note('Dispatch On Time', 'Process orders promptly, upload accurate tracking and hand over the correct product.'),
      _note('Protect Product Quality', 'Use accurate descriptions, correct sizes and careful packaging to prevent verified faults.'),
      _note('Resolve Customer Issues', 'Respond to genuine complaints and improve the issues behind low ratings.'),
      _note('Restriction Recovery', 'Three verified seller-fault events in 90 days can temporarily pause new order intake. Complete five successful deliveries after the latest verified event to recover order intake.'),
      const SizedBox(height: 12),
      const Text('Important: Customer-requested cancellations, valid refunds and courier-side issues are shown in performance metrics but are not counted as verified seller faults by this level calculation.', style: TextStyle(fontSize: 12, color: Colors.grey)),
    ]),
  );
  static Widget _tier(String title, String rule, IconData icon) => Card(child: ListTile(leading: const Icon(Icons.workspace_premium_outlined, color: green, size: 30), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)), subtitle: Text(rule)));
  static Widget _note(String title, String body) => Card(child: ListTile(leading: const Icon(Icons.check_circle_outline, color: green), title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)), subtitle: Text(body)));
}
