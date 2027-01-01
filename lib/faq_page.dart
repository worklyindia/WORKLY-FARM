import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'support_page.dart';

class FaqPage extends StatefulWidget {
  const FaqPage({super.key});
  @override
  State<FaqPage> createState() => _FaqPageState();
}

class _FaqPageState extends State<FaqPage> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  static const List<_Faq> _faqs = [
    _Faq('Orders', 'How Do I Place An Order?', 'Choose A Product, Select The Required Quantity, Add It To Your Cart And Continue To Checkout. Confirm Your Delivery Address And Payment Method Before Placing The Order.'),
    _Faq('Orders', 'Where Can I See My Orders?', 'Open More And Select My Orders. You Can View Order Details, Current Status And Available Actions There.'),
    _Faq('Orders', 'Can I Cancel My Order?', 'You Can Cancel An Eligible Order Before The Delivery Partner Confirms Pickup / Handover. After Handover, The Cancellation Option Is Unavailable; You Can Use The Eligible Return Or Refund Process.'),
    _Faq('Payments', 'Which Payment Methods Are Available?', 'Available Online Payment Methods And Cash On Delivery (COD) Are Shown At Checkout. Availability Depends On The Order, Delivery PIN Code, Seller Settings And Payment Provider.'),
    _Faq('Payments', 'When Is My Online Payment Confirmed?', 'An Online Order Is Confirmed After The Payment Provider Result Is Verified By Workly Mart. If Money Is Debited But The Order Is Not Updated, Please Contact Help & Support With Your Payment Reference.'),
    _Faq('Payments', 'How Does Cash On Delivery Work?', 'If COD Is Available At Checkout, Pay The Delivery Amount When Your Order Is Delivered. Keep The Correct Amount Ready And Check The Package Before Accepting It Where The Delivery Process Allows.'),
    _Faq('Delivery', 'How Can I Track My Delivery?', 'Open My Orders And Select The Relevant Order To View Available Delivery Updates. Tracking Events Depend On The Delivery Partner And May Take Time To Refresh.'),
    _Faq('Delivery', 'Why Is Delivery Not Available For My PIN Code?', 'Delivery Depends On Seller Pickup Location, Destination PIN Code, Package Details And Delivery Partner Serviceability. Try Another Eligible Seller Or Contact Support.'),
    _Faq('Returns', 'How Do I Request A Return?', 'Open The Delivered Order And Use The Return Option If It Is Available. Select The Reason And Submit Accurate Details And Supporting Photos If Requested. Standard Return requests should be submitted within the displayed eligibility window; statutory consumer rights remain unaffected.'),
    _Faq('Refunds', 'Where Will My Prepaid Refund Be Sent?', 'An Approved Prepaid Refund Is Initiated To The Original Payment Source. Your Bank Or Payment Provider May Need Additional Time To Reflect The Credit.'),
    _Faq('Refunds', 'How Does A COD Refund Work?', 'After A Return Is Picked Up, You May Be Asked To Submit Bank Or UPI Details. Payout Is Processed Only After The Returned Parcel Is Received And COD Settlement Is Verified. Never Share Your OTP Or UPI PIN.'),
    _Faq('Account', 'How Do I Update My Profile Or Address?', 'Open More To Edit Your Profile Or Manage Saved Delivery Addresses. Select The Correct Address At Checkout Before Confirming Your Order.'),
    _Faq('Sellers', 'How Can I Sell On Workly Mart?', 'Open More And Select Sell On Workly Mart. Complete The Seller Application And Required Business, Identity, Bank And Product Information. Selling Starts Only After Required Approval.'),
    _Faq('Support', 'How Do I Contact Customer Support?', 'Open More And Select Help & Support. Submit A Ticket With Your Issue, Order ID If Available, And Clear Details. You Can Follow The Ticket Status And Replies On The Same Page.'),
  ];

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final filtered = _faqs.where((f) => q.isEmpty || f.category.toLowerCase().contains(q) || f.question.toLowerCase().contains(q) || f.answer.toLowerCase().contains(q)).toList();
    final groups = <String, List<_Faq>>{};
    for (final faq in filtered) { groups.putIfAbsent(faq.category, () => []).add(faq); }
    return Scaffold(
      appBar: AppBar(title: const Text('Frequently Asked Questions')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
        children: [
          Text('How Can We Help?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 6),
          Text('Find Quick Answers About Shopping On Workly Mart.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 16),
          TextField(
            controller: _search,
            onChanged: (v) => setState(() => _query = v),
            decoration: InputDecoration(
              hintText: 'Search Questions',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _query.isEmpty ? null : IconButton(icon: const Icon(Icons.close), onPressed: () { _search.clear(); setState(() => _query = ''); }),
            ),
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty) const Padding(padding: EdgeInsets.all(WorklySpace.x6), child: Center(child: Text('No Matching Questions Found. Try Another Search.'))),
          for (final entry in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.only(top: 12, bottom: 6),
              child: Text(entry.key, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)),
            ),
            for (final faq in entry.value)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                clipBehavior: Clip.antiAlias,
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  title: Text(faq.question, style: const TextStyle(fontWeight: FontWeight.w700)),
                  children: [Align(alignment: AlignmentDirectional.centerStart, child: Text(faq.answer, style: const TextStyle(height: 1.5)))],
                ),
              ),
          ],
          const SizedBox(height: 18),
          Card(child: ListTile(
            leading: const Icon(Icons.support_agent_outlined),
            title: const Text('Still Need Help?', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('Contact Workly Mart Customer Support.'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const SupportPage())),
          )),
        ],
      ),
    );
  }
}

class _Faq {
  const _Faq(this.category, this.question, this.answer);
  final String category;
  final String question;
  final String answer;
}
