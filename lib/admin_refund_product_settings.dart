import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRefundProductSettingsPage extends StatefulWidget {
  const AdminRefundProductSettingsPage({super.key});
  @override State<AdminRefundProductSettingsPage> createState()=>_AdminRefundProductSettingsPageState();
}

class _AdminRefundProductSettingsPageState extends State<AdminRefundProductSettingsPage> {
  final db=Supabase.instance.client;
  bool loading=true,saving=false;
  bool customerMind=true,sellerFault=true,workly=false;
  bool refundDeliveryFault=true,refundDeliveryMind=false,verifiedOnly=true,enabled=true;
  String? error;

  @override void initState(){super.initState();load();}
  Future<void> load()async{
    setState(()=>loading=true);
    try{
      final r=await db.from('refund_product_settings').select().eq('id',1).single();
      customerMind=r['customer_changed_mind_pays_reverse_pickup']==true;
      sellerFault=r['seller_fault_pays_reverse_pickup']==true;
      workly=r['workly_pays_reverse_pickup']==true;
      refundDeliveryFault=r['refund_original_delivery_on_seller_fault']==true;
      refundDeliveryMind=r['refund_original_delivery_on_customer_change_mind']==true;
      verifiedOnly=r['deduct_only_verified_actual_reverse_charge']==true;
      enabled=r['is_enabled']==true;
      error=null;
    }catch(e){error='Could Not Load Refund Product Settings: $e';}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> save()async{
    setState(()=>saving=true);
    try{
      final user=db.auth.currentUser;
      if(user==null)throw Exception('Admin Sign-In Required.');
      await db.from('refund_product_settings').update({
        'customer_changed_mind_pays_reverse_pickup':customerMind,
        'seller_fault_pays_reverse_pickup':sellerFault,
        'workly_pays_reverse_pickup':workly,
        'refund_original_delivery_on_seller_fault':refundDeliveryFault,
        'refund_original_delivery_on_customer_change_mind':refundDeliveryMind,
        'deduct_only_verified_actual_reverse_charge':verifiedOnly,
        'is_enabled':enabled,
        'updated_at':DateTime.now().toUtc().toIso8601String(),
        'updated_by':user.id,
      }).eq('id',1);
      if(mounted){setState(()=>error=null);ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Refund Product Settings Saved.')));}
    }catch(e){if(mounted)setState(()=>error='Save Failed: $e');}
    if(mounted)setState(()=>saving=false);
  }
  Widget toggle(String title,String subtitle,bool value,ValueChanged<bool> onChanged)=>SwitchListTile(
    contentPadding:EdgeInsets.zero,title:Text(title,style:const TextStyle(fontWeight:FontWeight.w700)),
    subtitle:Text(subtitle),value:value,onChanged:loading||saving?null:onChanged);
  @override Widget build(BuildContext context)=>Scaffold(
    appBar:AppBar(title:const Text('Refund Product Settings'),actions:[IconButton(onPressed:loading||saving?null:load,icon:const Icon(Icons.refresh))]),
    body:loading?const Center(child:CircularProgressIndicator()):ListView(padding:const EdgeInsets.all(16),children:[
      Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        const Text('Return & Refund Rules',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),
        const SizedBox(height:6),
        const Text('Configure who bears reverse pickup costs and whether the original delivery fee is refunded. These are policy settings; only verified courier charges may be deducted.'),
        const Divider(height:28),
        toggle('Enable Refund Product Rules','Turn the configured return/refund rules on or off.',enabled,(v)=>setState(()=>enabled=v)),
        const Divider(),
        const Text('Customer Changed Mind',style:TextStyle(fontWeight:FontWeight.w900)),
        toggle('Customer Pays Reverse Pickup','Deduct only the actual, verified reverse pickup charge from the eligible refund.',customerMind,(v)=>setState(()=>customerMind=v)),
        toggle('Refund Original Delivery Fee','Return the original delivery fee when the customer changes their mind.',refundDeliveryMind,(v)=>setState(()=>refundDeliveryMind=v)),
        const Divider(),
        const Text('Wrong, Damaged Or Defective Product / Seller Fault',style:TextStyle(fontWeight:FontWeight.w900)),
        toggle('Seller Pays Reverse Pickup','Seller bears the verified reverse pickup charge for seller-fault returns.',sellerFault,(v)=>setState(()=>sellerFault=v)),
        toggle('Refund Original Delivery Fee','Refund the original delivery fee to the customer for seller-fault returns.',refundDeliveryFault,(v)=>setState(()=>refundDeliveryFault=v)),
        const Divider(),
        const Text('Other Cost Allocation',style:TextStyle(fontWeight:FontWeight.w900)),
        toggle('Workly Mart Pays Reverse Pickup','Use Workly Mart as the reverse pickup payer when selected by the return policy.',workly,(v)=>setState(()=>workly=v)),
        toggle('Deduct Only Verified Actual Charge','Never use an estimated or invented return charge for customer deductions.',verifiedOnly,(v)=>setState(()=>verifiedOnly=v)),
        if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        const SizedBox(height:12),
        SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:saving?null:save,icon:saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save),label:Text(saving?'Saving...':'Save / Update Refund Rules'))),
      ]))),
      const ListTile(leading:Icon(Icons.info_outline),title:Text('No Estimated Deductions'),subtitle:Text('Customer deductions must use a confirmed actual reverse pickup charge. Refund payment processing remains separate from courier charges.')),
    ]),
  );
}
