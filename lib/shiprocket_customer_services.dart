import 'package:flutter/material.dart';
import 'workly_spacing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ShiprocketReversePickupButton extends StatefulWidget {
  const ShiprocketReversePickupButton({super.key, required this.orderId, required this.sellerId, required this.sellerName});
  final String orderId, sellerId, sellerName;
  @override State<ShiprocketReversePickupButton> createState() => _ShiprocketReversePickupButtonState();
}
class _ShiprocketReversePickupButtonState extends State<ShiprocketReversePickupButton> {
  bool loading = false;
  Map<String,dynamic>? created;
  String? error;
  static const reasons = <String>[
    'Changed my mind','Bought by Mistake','Better price available',
    'Product damaged, but shipping box OK','Both product and shipping box damaged',
    'Wrong item was sent',"Item defective or doesn't work",'Missing parts or accessories',
    'Item arrived too late','Inaccurate website description','No longer needed',
    'Size not as expected','Item is damaged','Quality not as expected','Other',
  ];
  void note(String value) { if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(value))); }
  Future<Map<String,dynamic>> invoke(Map<String,dynamic> body) async {
    final response = await Supabase.instance.client.functions.invoke('shiprocket-customer-services', body: body);
    if (response.data is! Map) throw Exception('Invalid delivery service response.');
    final data = Map<String,dynamic>.from(response.data as Map);
    if (response.status < 200 || response.status >= 300 || data['error'] != null) {
      throw Exception(data['error']?.toString() ?? 'Delivery service request failed.');
    }
    return data;
  }
  Future<void> start() async {
    String reason = 'Changed my mind';
    final chosen = await showDialog<String>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx,setDialogState) => AlertDialog(
      title: const Text('Request Product Return'),
      content: DropdownButtonFormField<String>(
        value: reason, isExpanded: true, decoration: const InputDecoration(labelText: 'Return Reason'),
        items: reasons.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
        onChanged: (v)=>setDialogState(()=>reason=v??reason),
      ),
      actions: [
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,reason),child:const Text('Check pickup options')),
      ],
    )));
    if (chosen == null) return;
    setState(()=>loading=true);
    try {
      final base = {'action':'create_reverse_pickup','order_id':widget.orderId,'seller_id':widget.sellerId,'return_reason':chosen};
      final quote = await invoke(base);
      final options = (quote['return_couriers'] as List? ?? []).whereType<Map>().map((x)=>Map<String,dynamic>.from(x)).toList();
      if (quote['quote_required'] == true) {
        if (options.isEmpty) throw Exception('No reverse-pickup courier is available.');
        String selectedId = options.first['courier_company_id'].toString();
        final selected = await showDialog<Map<String,dynamic>>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx,setDialogState) {
          final current = options.firstWhere((x)=>x['courier_company_id'].toString()==selectedId);
          return AlertDialog(
            title: const Text('Reverse Pickup Charges'),
            content: SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('Choose a courier. Return pickup charges are separate from the original delivery.'),
              const SizedBox(height:12),
              DropdownButtonFormField<String>(
                value:selectedId,isExpanded:true,decoration:const InputDecoration(labelText:'Courier'),
                items:options.map((x)=>DropdownMenuItem(value:x['courier_company_id'].toString(),
                  child:Text(x['courier_name'].toString()+' • ₹'+(x['rate'] as num).toStringAsFixed(2),overflow:TextOverflow.ellipsis))).toList(),
                onChanged:(v)=>setDialogState(()=>selectedId=v??selectedId),
              ),
              const SizedBox(height:12),
              Text('Return Pickup Charge: ₹'+(current['rate'] as num).toStringAsFixed(2),style:const TextStyle(fontWeight:FontWeight.w900)),
            ])),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
              FilledButton(onPressed:()=>Navigator.pop(ctx,current),child:const Text('Confirm charge and book pickup')),
            ],
          );
        }));
        if (selected == null) return;
        final result = await invoke({...base,'courier_company_id':selected['courier_company_id'],'confirmed_return_rate':selected['rate']});
        if (result['return'] is Map) created = Map<String,dynamic>.from(result['return'] as Map);
      } else if (quote['return'] is Map) {
        created = Map<String,dynamic>.from(quote['return'] as Map);
      }
      if (mounted) { setState(()=>error=null); note('Reverse Pickup Created. AWB: '+(created?['awb_code']?.toString() ?? 'Pending')); }
    } catch (e) {
      if (mounted) setState(()=>error=e.toString());
      note('Return Request Failed: '+e.toString());
    } finally { if (mounted) setState(()=>loading=false); }
  }
  @override Widget build(BuildContext context) {
    if (created != null) {
      final awb = created!['awb_code']?.toString() ?? '';
      return Card(child:ListTile(
        leading:const Icon(Icons.assignment_return_outlined),
        title:const Text('Reverse Pickup Requested'),
        subtitle:Text('AWB: '+(awb.isEmpty?'Pending':awb)+' • '+(created!['status']?.toString() ?? 'Processing')),
        trailing:const Icon(Icons.check_circle_outline),
      ));
    }
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      OutlinedButton.icon(
        onPressed:loading?null:start,
        icon:loading?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.assignment_return_outlined),
        label:Text(loading?'Checking Pickup...':'Request Return • '+widget.sellerName),
      ),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error,fontSize:12)),
    ]);
  }
}
