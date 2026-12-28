import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _evMoney(num n) => '₹' + n.toStringAsFixed(2);
String _evDate(dynamic v) {
  final d = DateTime.tryParse((v ?? '').toString())?.toLocal();
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return d.day.toString().padLeft(2,'0') + ' ' +
    const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.month-1] +
    ' ' + d.year.toString() + ', ' + h.toString() + ':' +
    d.minute.toString().padLeft(2,'0') + ' ' + (d.hour >= 12 ? 'PM' : 'AM');
}
class AdminRazorpayEventsPage extends StatefulWidget {
  const AdminRazorpayEventsPage({super.key});
  @override State<AdminRazorpayEventsPage> createState()=>_AdminRazorpayEventsPageState();
}
class _AdminRazorpayEventsPageState extends State<AdminRazorpayEventsPage> {
  List<Map<String,dynamic>> rows=[]; bool loading=true; String filter='all',search=''; String? error; num captured=0,refunded=0;
  @override void initState(){super.initState();load();}
  Future<void> load() async {
    setState(()=>loading=true); captured=0; refunded=0; error=null;
    try {
      final db=Supabase.instance.client;
      final p=await db.from('payment_transactions').select('id,order_id,provider_order_id,provider_payment_id,amount,currency,status,signature_verified,webhook_event_id,failure_code,failure_message,created_at,captured_at').eq('provider','razorpay').order('created_at',ascending:false).limit(150);
      final r=await db.from('refund_transactions').select('id,order_id,provider_refund_id,amount,status,failure_message,created_at,updated_at,payment_transaction_id').eq('provider','razorpay').order('created_at',ascending:false).limit(150);
      final all=<Map<String,dynamic>>[];
      for(final x in p){final m=Map<String,dynamic>.from(x);m['_kind']='Payment';all.add(m);if(m['status']=='captured')captured+=(m['amount'] as num?)??0;}
      for(final x in r){final m=Map<String,dynamic>.from(x);m['_kind']='Refund';all.add(m);if(m['status']=='processed')refunded+=(m['amount'] as num?)??0;}
      all.sort((a,b)=>(b['created_at']??'').toString().compareTo((a['created_at']??'').toString()));
      if(mounted)setState(()=>rows=all);
    } catch(_){error='Could Not Load Payment Records. Verify Admin Access And Try Again.';}
    if(mounted)setState(()=>loading=false);
  }
  List<Map<String,dynamic>> get visible=>rows.where((r){
    final s=(r['status']??'').toString().toLowerCase(),k=r['_kind'];
    final ok=filter=='all'||(filter=='payments'&&k=='Payment')||(filter=='refunds'&&k=='Refund')||(filter=='failed'&&s.contains('fail'))||(filter=='captured'&&s=='captured')||(filter=='processed'&&s=='processed');
    final q=search.toLowerCase(); final hay=[r['id'],r['order_id'],r['provider_order_id'],r['provider_payment_id'],r['provider_refund_id'],r['status'],r['failure_message']].join(' ').toLowerCase();
    return ok&&(q.isEmpty||hay.contains(q));
  }).toList();
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Razorpay Payment Events'),actions:[IconButton(onPressed:loading?null:load,icon:const Icon(Icons.refresh))]),body:RefreshIndicator(onRefresh:load,child:ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:Padding(padding:const EdgeInsets.all(16),child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text(_evMoney(captured-refunded),style:const TextStyle(fontSize:27,fontWeight:FontWeight.w900)),
      const Text('Net Captured Amount',style:TextStyle(fontWeight:FontWeight.w700)),
      const SizedBox(height:12),Row(children:[Expanded(child:_evMetric('Captured',_evMoney(captured))),Expanded(child:_evMetric('Refunded',_evMoney(refunded))),Expanded(child:_evMetric('Records',rows.length.toString()))]),
      const SizedBox(height:7),const Text('Calculated From Recorded Razorpay Transactions',style:TextStyle(fontSize:10,color:Colors.grey)),
    ]))),
    const SizedBox(height:12),
    TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search Order, Payment Or Refund ID',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search=v)),
    const SizedBox(height:10),
    Wrap(spacing:7,runSpacing:7,children:[for(final f in [('all','All Events'),('payments','Payments'),('refunds','Refunds'),('captured','Captured'),('processed','Refunded'),('failed','Failed')]) ChoiceChip(label:Text(f.$2),selected:filter==f.$1,onSelected:(_)=>setState(()=>filter=f.$1))]),
    if(loading&&rows.isEmpty)const Center(child:Padding(padding:EdgeInsets.all(28),child:CircularProgressIndicator())),
    if(error!=null)Padding(padding:const EdgeInsets.all(12),child:Text(error!,style:const TextStyle(color:Colors.red))),
    if(!loading&&visible.isEmpty&&error==null)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('No Payment Events Found'))),
    for(final r in visible)Card(margin:const EdgeInsets.only(bottom:9),child:ListTile(
      onTap:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,showDragHandle:true,builder:(_)=>_PaymentEventDetails(row:r)),
      leading:CircleAvatar(child:Icon(r['_kind']=='Refund'?Icons.currency_exchange:Icons.payments_outlined)),
      title:Text(r['_kind'].toString()+' · '+(r['status']??'Unknown').toString().toUpperCase(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
      subtitle:Text('Order '+(r['order_id']??'—').toString()+'\n'+_evDate(r['created_at'])),trailing:Text(_evMoney((r['amount'] as num?)??0),style:const TextStyle(fontWeight:FontWeight.w800)),isThreeLine:true,
    )),
  ])));
}
Widget _evMetric(String label,String value)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(value,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w800)),Text(label,style:const TextStyle(fontSize:10,color:Colors.grey))]);

class AdminShiprocketEventsPage extends StatefulWidget {
  const AdminShiprocketEventsPage({super.key});
  @override State<AdminShiprocketEventsPage> createState()=>_AdminShiprocketEventsPageState();
}
class _AdminShiprocketEventsPageState extends State<AdminShiprocketEventsPage>{
  List<Map<String,dynamic>> rows=[];bool loading=true,balanceLoading=true,retrying=false;num? balance;String filter='all',search='';String? error,balanceError;
  @override void initState(){super.initState();load();loadBalance();}
  Future<void> load()async{
    setState(()=>loading=true);
    try{final data=await Supabase.instance.client.from('shiprocket_webhook_events').select('id,event_fingerprint,event_type,event_status,awb_code,shipment_id,return_id,order_id,status_text,event_time,received_at,processed_at,matched,error_message,payload,source,retry_count,duplicate_count,last_received_at').order('received_at',ascending:false).limit(200);
      if(mounted)setState(()=>rows=List<Map<String,dynamic>>.from(data));error=null;
    }catch(_){error='Could Not Load Events. Confirm Admin Role And Event Read Permissions.';}
    if(mounted)setState(()=>loading=false);
  }
  Future<void> loadBalance()async{
    setState(()=>balanceLoading=true);
    try{final res=await Supabase.instance.client.functions.invoke('shiprocket-api',body:{'action':'wallet_balance'});final d=res.data;
      if(res.status<200||res.status>=300||d is! Map||d['connected']!=true)throw Exception(d is Map?(d['error']??'Wallet Balance Unavailable'):'Wallet Balance Unavailable');
      if(mounted)setState(()=>balance=(d['balance_amount'] as num));balanceError=null;
    }catch(e){balanceError=e.toString();}
    if(mounted)setState(()=>balanceLoading=false);
  }
  Future<void> retry(Map<String,dynamic> r)async{
    setState(()=>retrying=true);
    try{final res=await Supabase.instance.client.functions.invoke('shiprocket-webhook-retry',body:{'event_id':r['id']});final d=res.data;
      if(res.status<200||res.status>=300||(d is Map&&d['success']==false))throw Exception(d is Map?(d['error']??'Retry Failed'):'Retry Failed');
      if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Webhook Retry Completed.')));await load();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text('Retry Failed: '+e.toString())));}
    finally{if(mounted)setState(()=>retrying=false);}
  }
  List<Map<String,dynamic>> get visible=>rows.where((r){
    final s=(r['event_status']??'').toString().toLowerCase(),t=(r['event_type']??'').toString().toLowerCase();
    final ok=filter=='all'||(filter=='processed'&&s=='processed')||(filter=='failed'&&s=='failed')||(filter=='unmatched'&&r['matched']==false)||(filter=='ndr'&&t.contains('ndr'))||(filter=='reverse'&&(r['return_id']!=null||t.contains('return')||t.contains('reverse')));
    final q=search.toLowerCase(),hay=[r['awb_code'],r['status_text'],r['event_type'],r['event_status'],r['order_id'],r['error_message'],r['payload']].join(' ').toLowerCase();
    return ok&&(q.isEmpty||hay.contains(q));
  }).toList();
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Shiprocket Events'),actions:[IconButton(onPressed:loading||balanceLoading?null:(){load();loadBalance();},icon:const Icon(Icons.refresh))]),body:RefreshIndicator(onRefresh:()async{await load();await loadBalance();},child:ListView(padding:const EdgeInsets.all(16),children:[
    Card(child:Padding(padding:const EdgeInsets.all(17),child:Row(children:[
      const Icon(Icons.account_balance_wallet_outlined,size:30),const SizedBox(width:12),
      Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text(balanceLoading?'Loading Balance':balance==null?'Balance Unavailable':_evMoney(balance!),style:const TextStyle(fontSize:24,fontWeight:FontWeight.w900)),
        const Text('Shiprocket Wallet Balance',style:TextStyle(fontWeight:FontWeight.w700)),
        if(balanceError!=null)Text(balanceError!,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.red,fontSize:10)),
      ])),IconButton(onPressed:balanceLoading?null:loadBalance,icon:const Icon(Icons.refresh)),
    ]))),
    const SizedBox(height:12),
    Row(children:[Expanded(child:_shipStat('Total',rows.length)),Expanded(child:_shipStat('Processed',rows.where((r)=>r['event_status']=='processed').length)),Expanded(child:_shipStat('Failed',rows.where((r)=>r['event_status']=='failed').length)),Expanded(child:_shipStat('NDR',rows.where((r)=>(r['event_type']??'').toString().toLowerCase().contains('ndr')).length))]),
    const SizedBox(height:12),
    TextField(decoration:const InputDecoration(prefixIcon:Icon(Icons.search),hintText:'Search AWB, Order, Status Or Event',border:OutlineInputBorder()),onChanged:(v)=>setState(()=>search=v)),
    const SizedBox(height:10),
    Wrap(spacing:7,runSpacing:7,children:[for(final f in [('all','All Events'),('processed','Processed'),('failed','Failed'),('unmatched','Unmatched AWB'),('ndr','NDR'),('reverse','Reverse Pickup')])ChoiceChip(label:Text(f.$2),selected:filter==f.$1,onSelected:(_)=>setState(()=>filter=f.$1))]),
    if(loading&&rows.isEmpty)const Center(child:Padding(padding:EdgeInsets.all(28),child:CircularProgressIndicator())),
    if(error!=null)Padding(padding:const EdgeInsets.all(12),child:Text(error!,style:const TextStyle(color:Colors.red))),
    if(!loading&&visible.isEmpty&&error==null)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('No Shiprocket Events Found'))),
    for(final r in visible)Card(margin:const EdgeInsets.only(bottom:9),child:ListTile(
      onTap:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,showDragHandle:true,builder:(_)=>_ShiprocketEventDetails(row:r,onRetry:()=>retry(r),retrying:retrying)),
      leading:CircleAvatar(child:Icon(r['event_status']=='failed'?Icons.error_outline:Icons.local_shipping_outlined)),
      title:Text((r['event_type']??'Webhook').toString()+' · '+(r['event_status']??'received').toString().toUpperCase(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
      subtitle:Text('AWB '+(r['awb_code']??'Not Available').toString()+'\n'+(r['status_text']??r['error_message']??'Webhook Received').toString()+' · '+_evDate(r['received_at']),maxLines:3),isThreeLine:true,trailing:const Icon(Icons.chevron_right),
    )),
  ])));
}
Widget _shipStat(String label,int value)=>Column(children:[Text(value.toString(),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),Text(label,style:const TextStyle(fontSize:10,color:Colors.grey))]);
class _PaymentEventDetails extends StatelessWidget{
  const _PaymentEventDetails({required this.row});final Map<String,dynamic> row;
  @override Widget build(BuildContext context)=>SafeArea(child:Padding(padding:const EdgeInsets.all(18),child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Payment Event Details',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),const SizedBox(height:12),for(final e in row.entries.where((e)=>!e.key.startsWith('_')))_eventDetail(e.key,e.value)]))));
}
class _ShiprocketEventDetails extends StatelessWidget{
  const _ShiprocketEventDetails({required this.row,required this.onRetry,required this.retrying});final Map<String,dynamic> row;final VoidCallback onRetry;final bool retrying;
  @override Widget build(BuildContext context)=>SafeArea(child:Padding(padding:const EdgeInsets.all(18),child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    const Text('Shiprocket Event Details',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),const SizedBox(height:12),
    for(final e in row.entries.where((e)=>e.key!='payload'))_eventDetail(e.key,e.value),
    const SizedBox(height:12),const Text('Raw Payload',style:TextStyle(fontWeight:FontWeight.w800)),SelectableText(row['payload']?.toString()??'—',style:const TextStyle(fontSize:11)),
    if(row['event_status']=='failed')Padding(padding:const EdgeInsets.only(top:16),child:SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:retrying?null:onRetry,icon:const Icon(Icons.replay),label:Text(retrying?'Retrying…':'Retry Failed Webhook')))),
  ]))));
}
Widget _eventDetail(String label,dynamic value)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
  SizedBox(width:132,child:Text(label.replaceAll('_',' ').toUpperCase(),style:const TextStyle(fontSize:10,color:Colors.grey,fontWeight:FontWeight.w700))),
  Expanded(child:SelectableText(value==null?'—':value.toString(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
]));
