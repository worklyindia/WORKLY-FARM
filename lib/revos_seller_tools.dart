import 'package:flutter/material.dart';
import 'workly_spacing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class RevosSellerToolsPage extends StatefulWidget {
  const RevosSellerToolsPage({super.key});
  @override State<RevosSellerToolsPage> createState() => _RevosSellerToolsPageState();
}

class _RevosSellerToolsPageState extends State<RevosSellerToolsPage> {
  final db = Supabase.instance.client;
  static const ranges = <String, int?>{
    'Today': 0, '7 day': 7, '30 day': 30, '6 Month': 180, '12 Month': 365,
  };
  String selectedRange = '30 day';
  bool loading = true;
  String? error;
  Map<String, dynamic>? seller;
  int deliveredOrders = 0;
  num grossSales = 0;

  @override void initState() { super.initState(); load(); }

  DateTime _rangeStart(String range) {
    final now = DateTime.now();
    if (range == 'Today') return DateTime(now.year, now.month, now.day);
    return now.subtract(Duration(days: ranges[range] ?? 30));
  }

  Future<void> load({String? range}) async {
    if (range != null) selectedRange = range;
    setState(() { loading = true; error = null; });
    try {
      final user = db.auth.currentUser;
      if (user == null) throw Exception('Sign in required.');
      final profile = await db.from('seller_profiles')
          .select('id,store_name,verification_status,is_suspended')
          .eq('user_id', user.id).maybeSingle();
      if (profile == null || profile['verification_status'] != 'approved' || profile['is_suspended'] == true) {
        throw Exception('An active approved seller account is required.');
      }
      final rows = await db.rpc('get_my_seller_sales_summary', params: {
        'p_since': _rangeStart(selectedRange).toUtc().toIso8601String(),
      });
      final summary = rows is List && rows.isNotEmpty ? Map<String, dynamic>.from(rows.first) : <String, dynamic>{};
      if (!mounted) return;
      setState(() {
        seller = Map<String, dynamic>.from(profile);
        deliveredOrders = (summary['delivered_orders'] as num?)?.toInt() ?? 0;
        grossSales = (summary['gross_sales'] as num?) ?? 0;
        loading = false;
      });
    } catch (e) {
      if (mounted) setState(() { error = e.toString(); loading = false; });
    }
  }

  @override Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (loading) return Scaffold(appBar: AppBar(title: const Text('Seller Growth')), body: const Center(child: CircularProgressIndicator()));
    if (error != null) return Scaffold(appBar: AppBar(title: const Text('Seller Growth')), body: Center(child: Padding(
      padding: const EdgeInsets.all(WorklySpace.x6), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(error!, textAlign: TextAlign.center), const SizedBox(height: 12),
        OutlinedButton(onPressed: () => load(), child: const Text('Retry')),
      ]),
    )));
    return Scaffold(
      appBar: AppBar(title: const Text('Seller Growth'), actions: [IconButton(onPressed: () => load(), icon: const Icon(Icons.refresh))]),
      body: RefreshIndicator(onRefresh: () => load(), child: ListView(padding: const EdgeInsets.all(WorklySpace.x4), children: [
        Text(seller?['store_name']?.toString() ?? 'Store sales', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: ranges.keys.map((range) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ChoiceChip(label: Text(range), selected: selectedRange == range, onSelected: (_) => load(range: range)),
        )).toList())),
        const SizedBox(height: 18),
        Card(child: Padding(padding: const EdgeInsets.all(18), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$selectedRange sales', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 18),
          Text('₹${grossSales.toStringAsFixed(2)}', style: theme.textTheme.headlineMedium?.copyWith(fontWeight: FontWeight.w900, color: const Color(0xFF176B3A))),
          const SizedBox(height: 6),
          const Text('Sales from delivered orders'),
          const Divider(height: 28),
          Row(children: [
            const Icon(Icons.local_shipping_outlined, color: Color(0xFF176B3A)),
            const SizedBox(width: 10),
            const Expanded(child: Text('Delivered orders')),
            Text('$deliveredOrders', style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
          ]),
        ]))),
        const SizedBox(height: 10),
        Text('Includes delivered orders only.', style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ])),
    );
  }
}
