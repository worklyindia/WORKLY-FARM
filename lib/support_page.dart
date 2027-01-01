import 'package:flutter/material.dart';
import 'workly_icon.dart';
import 'workly_spacing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

class SupportPage extends StatefulWidget {
  const SupportPage({super.key});
  @override
  State<SupportPage> createState() => _SupportPageState();
}

class _SupportPageState extends State<SupportPage> {
  final _subject = TextEditingController();
  final _description = TextEditingController();
  final _orderId = TextEditingController();
  String _category = 'order';
  bool _loading = true, _sending = false;
  String? _error, _message;
  List<Map<String, dynamic>> _requests = [];

  static const _categories = <String, String>{
    'order': 'Order Issue',
    'payment': 'Payment Issue',
    'delivery': 'Delivery Issue',
    'cancellation': 'Cancellation',
    'return_refund': 'Return Or Refund',
    'account_privacy': 'Account Or Privacy',
    'seller_complaint': 'Seller Complaint',
    'other': 'Other',
  };

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    _orderId.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      if (mounted) setState(() { _loading = false; _error = 'Please Sign In To Contact Support.'; });
      return;
    }
    try {
      final rows = await Supabase.instance.client
          .from('customer_support_requests')
          .select('id,order_id,category,subject,description,status,admin_response,created_at,updated_at')
          .eq('customer_id', user.id)
          .order('created_at', ascending: false)
          .limit(30);
      if (mounted) setState(() => _requests = List<Map<String, dynamic>>.from(rows));
    } catch (e) {
      if (mounted) setState(() => _error = 'Could Not Load Support Requests: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _submit() async {
    if(_sending)return;
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      setState(() => _error = 'Please Sign In To Submit A Complaint.');
      return;
    }
    if (_subject.text.trim().length < 4 || _description.text.trim().length < 10) {
      setState(() => _error = 'Enter A Subject And At Least 10 Characters Of Details.');
      return;
    }
    final order = _orderId.text.trim();
    if (order.isNotEmpty && !RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(order)) {
      setState(() => _error = 'Enter The Full Order ID Or Leave It Blank.');
      return;
    }
    setState(() { _sending = true; _error = null; _message = null; });
    try {
      final result = await Supabase.instance.client
          .from('customer_support_requests')
          .insert({
            'customer_id': user.id,
            'order_id': order.isEmpty ? null : order,
            'category': _category,
            'subject': _subject.text.trim(),
            'description': _description.text.trim(),
          })
          .select('id')
          .single();
      _subject.clear();
      _description.clear();
      _orderId.clear();
      setState(() => _message = 'Complaint Submitted. Ticket ID: ${result['id']}');
      await _load();
    } catch (e) {
      setState(() => _error = 'Could Not Submit Your Request: $e');
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _status(String value) => value.replaceAll('_', ' ').split(' ').map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}').join(' ');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(
        padding: const EdgeInsets.all(WorklySpace.x4),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        children: [
          Card(child: Padding(
            padding: const EdgeInsets.all(WorklySpace.x4),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Customer Support', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              const Text('Contact support about orders, payments, delivery, returns, refunds or account privacy. Your ticket and replies appear below.'),
              const SizedBox(height: 12),
              const Text('We Aim To Acknowledge Consumer Complaints Within 48 Hours And Resolve Them Within One Month, As Required By Applicable E-Commerce Rules.'),
              const SizedBox(height: 8),
              const Text('National Consumer Helpline: 1915', style: TextStyle(fontWeight: FontWeight.w700)),
              TextButton(
                onPressed: () => launchUrl(Uri.parse('https://consumerhelpline.gov.in/'), mode: LaunchMode.externalApplication),
                child: const Text('National Consumer Helpline Website'),
              ),
            ]),
          )),
          const SizedBox(height: 12),
          Text('Create A Support Request', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _category,
            decoration: const InputDecoration(labelText: 'Issue Type', border: OutlineInputBorder()),
            items: _categories.entries.map((e) => DropdownMenuItem(value: e.key, child: Text(e.value))).toList(),
            onChanged: _sending ? null : (v) { if (v != null) setState(() => _category = v); },
          ),
          const SizedBox(height: 10),
          TextField(controller: _orderId, decoration: const InputDecoration(labelText: 'Order ID (Optional)', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _subject, maxLength: 140, decoration: const InputDecoration(labelText: 'Subject', border: OutlineInputBorder())),
          const SizedBox(height: 10),
          TextField(controller: _description, minLines: 4, maxLines: 8, maxLength: 5000, decoration: const InputDecoration(labelText: 'Describe Your Issue', alignLabelWithHint: true, border: OutlineInputBorder())),
          if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error))),
          if (_message != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_message!, style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w700))),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _sending ? null : _submit,
            icon: _sending ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.send_outlined),
            label: Text(_sending ? 'Submitting…' : 'Submit Complaint'),
          )),
          const SizedBox(height: 24),
          Text('Your Support Requests', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          if (_loading) const Center(child: Padding(padding: EdgeInsets.all(WorklySpace.x5), child: CircularProgressIndicator())),
          if (!_loading && _requests.isEmpty) const Text('No Support Requests Yet.'),
          for (final r in _requests) Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              title: Text(r['subject']?.toString() ?? 'Support Request', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${_status(r['status']?.toString() ?? 'open')} · ${_status(r['category']?.toString() ?? 'other')}'),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              children: [
                Align(alignment: AlignmentDirectional.centerStart, child: Text(r['description']?.toString() ?? '')),
                if ((r['admin_response'] ?? '').toString().isNotEmpty) ...[
                  const Divider(),
                  const Align(alignment: AlignmentDirectional.centerStart, child: Text('Workly Farm Response', style: TextStyle(fontWeight: FontWeight.w800))),
                  Align(alignment: AlignmentDirectional.centerStart, child: Text(r['admin_response'].toString())),
                ],
                Align(alignment: AlignmentDirectional.centerStart, child: Text('Ticket: ${r['id']}\nCreated: ${r['created_at']}')),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
