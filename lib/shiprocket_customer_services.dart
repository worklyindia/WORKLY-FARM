import 'package:flutter/material.dart';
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
      title: const Text('Request Refund & Product Return'),
      content: DropdownButtonFormField<String>(
        value: reason, isExpanded: true, decoration: const InputDecoration(labelText: 'Return Reason'),
        items: reasons.map((x)=>DropdownMenuItem(value:x,child:Text(x))).toList(),
        onChanged: (v)=>setDialogState(()=>reason=v??reason),
      ),
      actions: [
        TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,reason),child:const Text('Check Pickup Options')),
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
        final preview = quote['refund_preview'] is Map
            ? Map<String,dynamic>.from(quote['refund_preview'] as Map)
            : throw Exception('Refund Preview Is Unavailable. Refresh The Courier Quote.');
        final productPrice = (preview['product_amount'] as num?)?.toDouble() ?? 0;
        final originalDelivery = (preview['original_delivery_fee'] as num?)?.toDouble() ?? 0;
        final existingReverseCharge = (preview['existing_reverse_charge'] as num?)?.toDouble() ?? 0;
        final customerPct = (preview['customer_percent'] as num?)?.toDouble() ?? 0;
        final sellerPct = (preview['seller_percent'] as num?)?.toDouble() ?? 0;
        final worklyPct = (preview['workly_mart_percent'] as num?)?.toDouble() ?? 0;
        final refundOriginalDelivery = preview['refund_original_delivery'] == true;
        String money(num value) => '₹'+value.toStringAsFixed(2);
        String selectedId = options.first['courier_company_id'].toString();
        final selected = await showDialog<Map<String,dynamic>>(context: context, builder: (ctx) => StatefulBuilder(builder: (ctx,setDialogState) {
          final current = options.firstWhere((x)=>x['courier_company_id'].toString()==selectedId);
          final reverseTotal = existingReverseCharge + (current['rate'] as num).toDouble();
          final customerShare = (reverseTotal*customerPct/100*100).roundToDouble()/100;
          final sellerShare = (reverseTotal*sellerPct/100*100).roundToDouble()/100;
          final worklyShare = (reverseTotal*worklyPct/100*100).roundToDouble()/100;
          final deliveryRefund = refundOriginalDelivery ? originalDelivery : 0.0;
          final customerRefund = (productPrice+deliveryRefund-customerShare).clamp(0,double.infinity).toDouble();
          return AlertDialog(
            title: const Text('Refund & Reverse Pickup Charges'),
            content: SingleChildScrollView(child:Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Text('Select A Courier. Customer Refund Is Calculated Using Admin Shared Cost Settings And Confirmed Reverse Courier Charges.'),
              const SizedBox(height:12),
              DropdownButtonFormField<String>(
                value:selectedId,isExpanded:true,decoration:const InputDecoration(labelText:'Courier'),
                items:options.map((x)=>DropdownMenuItem(value:x['courier_company_id'].toString(),
                  child:Text(x['courier_name'].toString()+' • '+money(x['rate'] as num),overflow:TextOverflow.ellipsis))).toList(),
                onChanged:(v)=>setDialogState(()=>selectedId=v??selectedId),
              ),
              const SizedBox(height:14),
              Text('Product Price: '+money(productPrice)),
              Text('Reverse Delivery Charge: '+money(reverseTotal)),
              Text('Customer Share ('+customerPct.toStringAsFixed(0)+'%): − '+money(customerShare)),
              Text('Seller Share ('+sellerPct.toStringAsFixed(0)+'%): '+money(sellerShare)),
              Text('Workly Mart Share ('+worklyPct.toStringAsFixed(0)+'%): '+money(worklyShare)),
              if(deliveryRefund>0)Text('Original Delivery Refund: + '+money(deliveryRefund)),
              const Divider(height:22),
              Text('Estimated Customer Refund: '+money(customerRefund),style:const TextStyle(fontWeight:FontWeight.w900,fontSize:16)),
              const SizedBox(height:8),
              const Text('Final Razorpay Refund Is Sent Only After Reverse Courier Pickup Is Confirmed. For Multiple Sellers, The Estimate Updates As Each Courier Is Selected.',style:TextStyle(fontSize:12)),
            ])),
            actions:[
              TextButton(onPressed:()=>Navigator.pop(ctx),child:const Text('Cancel')),
              FilledButton(onPressed:()=>Navigator.pop(ctx,current),child:const Text('Confirm Charge & Book')),
            ],
          );
        }));
        if (selected == null) return;
        final result = await invoke({...base,'courier_company_id':selected['courier_company_id'],'confirmed_return_rate':selected['rate']});
        if (result['return'] is Map) created = Map<String,dynamic>.from(result['return'] as Map);
      } else if (quote['return'] is Map) {
        created = Map<String,dynamic>.from(quote['return'] as Map);
      }
      if (mounted) { setState(()=>error=null); note('Reverse Pickup Created. Refund Will Be Processed After Courier Pickup. AWB: '+(created?['awb_code']?.toString() ?? 'Pending')); }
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
        label:Text(loading?'Checking Pickup...':'Request Refund • '+widget.sellerName),
      ),
      if(error!=null)Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error,fontSize:12)),
    ]);
  }
}
