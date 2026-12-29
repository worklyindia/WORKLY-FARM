import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AdminRefundProductSettingsPage extends StatefulWidget {
  const AdminRefundProductSettingsPage({super.key});
  @override State<AdminRefundProductSettingsPage> createState()=>_AdminRefundProductSettingsPageState();
}

class _AdminRefundProductSettingsPageState extends State<AdminRefundProductSettingsPage> {
  final db=Supabase.instance.client;
  bool loading=true,saving=false,loadingReturns=false;
  List<Map<String,dynamic>> returnRequests=[];
  bool customerMind=true,sellerFault=true,workly=false;
  bool refundDeliveryFault=true,refundDeliveryMind=false,enabled=true;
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
      enabled=r['is_enabled']==true;
      error=null;
      await loadReturns();
    }catch(e){error='Could Not Load Refund Product Settings: $e';}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> loadReturns() async {
    if(!mounted)return;
    setState(()=>loadingReturns=true);
    try{
      final rows=await db.from('return_requests')
        .select('id,order_id,customer_id,reason,description,return_type,status,created_at,orders(payment_method,payment_status)')
        .eq('status','received')
        .order('created_at',ascending:false);
      returnRequests=List<Map<String,dynamic>>.from(rows).where((r){
        final order=r['orders'];
        if(order is! Map)return false;
        final method=order['payment_method']?.toString().toLowerCase();
        final payment=order['payment_status']?.toString().toLowerCase();
        return method=='razorpay' && ['paid','captured','completed','success'].contains(payment);
      }).toList();
    }catch(e){error='Could Not Load Received Refund Requests: $e';}
    if(mounted)setState(()=>loadingReturns=false);
  }

  Future<void> processReturn(Map<String,dynamic> row) async {
    final amountController=TextEditingController();
    String returnType=row['return_type']?.toString()=='customer_changed_mind'
      ? 'customer_changed_mind' : 'seller_fault';
    try{
      final approved=await showDialog<bool>(context:context,builder:(dialogContext)=>StatefulBuilder(
        builder:(dialogContext,setDialogState)=>AlertDialog(
          title:const Text('Process Product Refund'),
          content:Column(mainAxisSize:MainAxisSize.min,children:[
            const Text('Enter Product Amount Only. Configured Delivery Refund And Verified Reverse Pickup Deduction Will Be Applied Automatically.'),
            const SizedBox(height:12),
            DropdownButtonFormField<String>(
              value:returnType,
              decoration:const InputDecoration(labelText:'Return Type'),
              items:const [
                DropdownMenuItem(value:'seller_fault',child:Text('Wrong / Damaged / Defective')),
                DropdownMenuItem(value:'customer_changed_mind',child:Text('Customer Changed Mind')),
              ],
              onChanged:(v)=>setDialogState(()=>returnType=v??'seller_fault'),
            ),
            const SizedBox(height:10),
            TextField(controller:amountController,keyboardType:const TextInputType.numberWithOptions(decimal:true),decoration:const InputDecoration(labelText:'Product Refund Amount (₹)')),
            const SizedBox(height:10),
            const Text('Selecting Start Refund will initiate a real Razorpay refund after server-side checks.',style:TextStyle(fontSize:12)),
          ]),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(dialogContext,false),child:const Text('Cancel')),
            FilledButton(onPressed:()=>Navigator.pop(dialogContext,true),child:const Text('Start Refund')),
          ],
        ),
      ));
      if(approved!=true)return;
      final productAmount=double.tryParse(amountController.text.trim());
      if(productAmount==null||!productAmount.isFinite||productAmount<=0)throw Exception('Enter A Valid Product Refund Amount.');
      setState(()=>saving=true);
      final response=await db.functions.invoke('razorpay-payments',body:{
        'action':'create-refund',
        'return_request_id':row['id'].toString(),
        'amount':productAmount,
        'return_type':returnType,
      });
      if(response.status<200||response.status>=300){
        final details=response.data is Map?(response.data as Map)['error']?.toString():null;
        throw Exception(details??'Razorpay Refund Could Not Be Initiated.');
      }
      final body=response.data is Map?Map<String,dynamic>.from(response.data as Map):<String,dynamic>{};
      final refundAmount=(body['refund_amount'] as num?)?.toDouble()??0;
      final reverseDeduction=(body['reverse_pickup_deduction'] as num?)?.toDouble()??0;
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund ₹${refundAmount.toStringAsFixed(2)} Initiated. Reverse Pickup Deduction ₹${reverseDeduction.toStringAsFixed(2)}. Reference: ${body['refund_id']??'Pending'}')));
      await loadReturns();
    }catch(e){
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Refund Failed: $e')));
    }finally{
      amountController.dispose();
      if(mounted)setState(()=>saving=false);
    }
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
        const ListTile(contentPadding:EdgeInsets.zero,leading:Icon(Icons.verified_outlined),title:Text('Only Verified Actual Reverse Charge'),subtitle:Text('Customer deductions always use the confirmed courier invoice amount. Estimates are never deducted.'),),
        if(error!=null)Padding(padding:const EdgeInsets.only(top:12),child:Text(error!,style:TextStyle(color:Theme.of(context).colorScheme.error))),
        const SizedBox(height:12),
        SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:saving?null:save,icon:saving?const SizedBox(width:18,height:18,child:CircularProgressIndicator(strokeWidth:2)):const Icon(Icons.save),label:Text(saving?'Saving...':'Save / Update Refund Rules'))),
      ]))),
      const ListTile(leading:Icon(Icons.info_outline),title:Text('No Estimated Deductions'),subtitle:Text('Customer deductions must use a confirmed actual reverse pickup charge. Refund payment processing remains separate from courier charges.')),
      const SizedBox(height:18),
      Row(children:[
        const Expanded(child:Text('Received Product Returns',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900))),
        IconButton(onPressed:loadingReturns||saving?null:loadReturns,icon:const Icon(Icons.refresh)),
      ]),
      const Text('Only delivered-back, Razorpay-paid return requests are listed here. COD refunds follow the COD payout verification process.',style:TextStyle(fontSize:12)),
      if(loadingReturns)const Padding(padding:EdgeInsets.all(20),child:Center(child:CircularProgressIndicator())),
      if(!loadingReturns&&returnRequests.isEmpty)const Card(child:Padding(padding:EdgeInsets.all(16),child:Text('No Eligible Received Returns.'))),
      for(final row in returnRequests)Card(child:Padding(padding:const EdgeInsets.all(14),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Order: ${row['order_id']}',style:const TextStyle(fontWeight:FontWeight.w800)),
        const SizedBox(height:4),
        Text(row['reason']?.toString()??'Return Request'),
        Text('Type: ${row['return_type']=='customer_changed_mind'?'Customer Changed Mind':'Seller Fault'}'),
        Text('Request: ${row['id']}'),
        const SizedBox(height:10),
        SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:saving?null:()=>processReturn(row),icon:const Icon(Icons.currency_rupee),label:const Text('Calculate & Start Refund'))),
      ]))),
    ]),
  );
}
