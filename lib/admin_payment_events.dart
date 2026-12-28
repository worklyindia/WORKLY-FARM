import 'dart:convert';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _evMoney(num n) => '₹' + n.toStringAsFixed(2);
String _evTitle(String v) => v.replaceAll('_',' ').split(' ').where((s)=>s.isNotEmpty).map((s)=>s[0].toUpperCase()+s.substring(1)).join(' ');
String _evDate(dynamic v) {
  final d = DateTime.tryParse((v ?? '').toString())?.toLocal();
  if (d == null) return '—';
  final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
  return d.day.toString().padLeft(2,'0') + ' ' +
    const ['Jan','Feb','Mar','Apr','May','Jun','Jul','Aug','Sep','Oct','Nov','Dec'][d.month-1] +
    ' ' + d.year.toString() + ', ' + h.toString() + ':' +
    d.minute.toString().padLeft(2,'0') + ' ' + (d.hour >= 12 ? 'PM' : 'AM');
}
const Map<String,List<String>> _rpEventGroups={
 'payment':['payment.authorized','payment.failed','payment.captured','payment.dispute.created','payment.dispute.won','payment.dispute.lost','payment.dispute.closed','payment.dispute.under_review','payment.dispute.action_required','payment.downtime.started','payment.downtime.updated','payment.downtime.resolved'],
 'order':['order.paid','order.notification.delivered','order.notification.failed'],
 'invoice':['invoice.paid','invoice.partially_paid','invoice.expired'],
 'subscription':['subscription.authenticated','subscription.paused','subscription.resumed','subscription.activated','subscription.pending','subscription.halted','subscription.charged'],
 'settlement':['settlement.processed'],'qr_code':['qr_code.closed','qr_code.created','qr_code.credited'],
 'fund_account':['fund_account.validation.completed','fund_account.validation.failed'],
 'refund':['refund.speed_changed','refund.processed','refund.failed','refund.created'],
 'account':['account.instantly_activated','account.activated_kyc_pending'],
 'payment_link':['payment_link.paid','payment_link.partially_paid','payment_link.expired','payment_link.cancelled'],
 'engage':['engage.rewards.disabled','engage.rewards.enabled','engage.rewards.denomination_disabled','engage.rewards.denomination_enabled','engage.rewards.denomination_updated','engage.rewards.discount_updated','engage.rewards.termsandconditions_updated','engage.inventory.low_stock','engage.balance.low_balance'],
};
const Map<String,IconData> _rpGroupIcons={'payment':Icons.credit_card_outlined,'order':Icons.shopping_cart_outlined,'invoice':Icons.description_outlined,'subscription':Icons.autorenew,'settlement':Icons.account_balance_wallet_outlined,'qr_code':Icons.qr_code_2,'fund_account':Icons.account_balance_outlined,'refund':Icons.currency_exchange,'account':Icons.manage_accounts_outlined,'payment_link':Icons.link,'engage':Icons.card_giftcard_outlined};
class AdminRazorpayEventsPage extends StatefulWidget {
 const AdminRazorpayEventsPage({super.key});
 @override State<AdminRazorpayEventsPage> createState()=>_AdminRazorpayEventsPageState();
}
class _AdminRazorpayEventsPageState extends State<AdminRazorpayEventsPage>{
 final db=Supabase.instance.client;final searchCtrl=TextEditingController();
 List<Map<String,dynamic>> rows=[];bool loading=true,loadingMore=false,more=false,balanceLoading=true;Map<String,dynamic>? walletBalance;String? balanceError;
 String group='all',eventType='all',period='all',search='';String? error;int offset=0;
 @override void initState(){super.initState();load();loadBalance();}
 Future<void> loadBalance()async{
  setState(()=>balanceLoading=true);
  try{final res=await db.functions.invoke('razorpay-payments',body:{'action':'owner-wallet-balance'});final d=res.data;
   if(res.status<200||res.status>=300||d is! Map||d['error']!=null)throw Exception(d is Map?(d['error']??'Wallet Balance Unavailable'):'Wallet Balance Unavailable');
   if(mounted)setState(()=>walletBalance=Map<String,dynamic>.from(d));balanceError=null;
  }catch(e){balanceError=e.toString();}
  if(mounted)setState(()=>balanceLoading=false);
 }
 @override void dispose(){searchCtrl.dispose();super.dispose();}
 Future<void> load({bool reset=true})async{
  if(reset){offset=0;setState(()=>loading=true);}else{setState(()=>loadingMore=true);}
  try{
   dynamic q=db.from('razorpay_events').select('id,event_id,event_type,category,account_id,entity_type,entity_id,amount_paise,currency,status,contact,email,error_code,error_description,notes,payload,signature_verified,handled,handler_note,event_created_at,created_at,updated_at');
   if(group!='all')q=q.eq('category',group);
   if(eventType!='all')q=q.eq('event_type',eventType);
   final now=DateTime.now();DateTime? from;
   if(period=='today')from=DateTime(now.year,now.month,now.day);
   if(period=='7')from=DateTime(now.year,now.month,now.day).subtract(const Duration(days:6));
   if(period=='30')from=DateTime(now.year,now.month,now.day).subtract(const Duration(days:29));
   if(period=='6m')from=DateTime(now.year,now.month-6,now.day);
   if(period=='1y')from=DateTime(now.year-1,now.month,now.day);
   if(from!=null)q=q.gte('created_at',from.toUtc().toIso8601String());
   final data=await q.order('created_at',ascending:false).order('id',ascending:false).range(offset,offset+99);
   final page=List<Map<String,dynamic>>.from(data);if(!mounted)return;
   setState(()=>rows=reset?page:[...rows,...page]);offset=rows.length;more=page.length==100;error=null;
  }catch(e){if(mounted)error='Could Not Load Razorpay Events. Confirm Admin Access And Apply Razorpay Event Audit Migration. $e';}
  if(mounted)setState(()=>loading=false);if(mounted)setState(()=>loadingMore=false);
 }
 List<Map<String,dynamic>> get visible{final q=search.trim().toLowerCase();if(q.isEmpty)return rows;return rows.where((r)=>[r['event_type'],r['entity_id'],r['event_id'],r['email'],r['contact'],r['status'],r['account_id'],r['error_description']].join(' ').toLowerCase().contains(q)).toList();}
 int groupCount(String g)=>g=='all'?rows.length:rows.where((r)=>r['category']==g).length;
 List<String> get eventTypes=>group=='all'?_rpEventGroups.values.expand((v)=>v).toList():(_rpEventGroups[group]??[]);
 bool isRisk(String t)=>['failed','expired','cancelled','halted','lost','low_'].any(t.contains);
 Future<void> copyCsv()async{
  String cell(dynamic v)=>'"'+(v??'').toString().replaceAll('"','""')+'"';
  final lines=<String>['Event ID,Event Type,Category,Entity ID,Amount Paise,Currency,Status,Email,Contact,Signature Verified,Created At'];
  for(final r in visible){lines.add([r['event_id'],r['event_type'],r['category'],r['entity_id'],r['amount_paise'],r['currency'],r['status'],r['email'],r['contact'],r['signature_verified'],r['created_at']].map(cell).join(','));}
  await Clipboard.setData(ClipboardData(text:lines.join('\r\n')));
  if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Filtered CSV Copied To Clipboard.')));
 }
 @override Widget build(BuildContext context){
  final captured=rows.where((r)=>r['event_type']=='payment.captured').fold<num>(0,(s,r)=>s+((r['amount_paise'] as num?)??0));
  final refunded=rows.where((r)=>r['event_type']=='refund.processed').fold<num>(0,(s,r)=>s+((r['amount_paise'] as num?)??0));
  return Scaffold(appBar:AppBar(title:const Text('Razorpay Payment Events'),actions:[
   IconButton(tooltip:'Copy Filtered CSV',onPressed:visible.isEmpty?null:copyCsv,icon:const Icon(Icons.download_outlined)),
   IconButton(tooltip:'Refresh',onPressed:loading||balanceLoading?null:(){load();loadBalance();},icon:const Icon(Icons.refresh)),
  ]),body:RefreshIndicator(onRefresh:()=>load(),child:ListView(padding:const EdgeInsets.only(bottom:24),children:[
   SizedBox(height:50,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:10),children:[
    _groupChip('all','All',Icons.grid_view_rounded),
    for(final e in _rpEventGroups.entries)_groupChip(e.key,_evTitle(e.key),_rpGroupIcons[e.key]??Icons.circle_outlined),
   ])),const Divider(height:1),
   Card(margin:const EdgeInsets.fromLTRB(16,10,16,4),child:Padding(padding:const EdgeInsets.all(14),child:Row(children:[const Icon(Icons.account_balance_wallet_outlined,size:27),const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[Text(balanceLoading?'Loading Balance':walletBalance==null?'Balance Unavailable':_evMoney(((walletBalance?['balance_paise'] as num?)??0)/100),style:const TextStyle(fontSize:22,fontWeight:FontWeight.w900)),const Text('Razorpay Wallet Balance',style:TextStyle(fontWeight:FontWeight.w700)),const Text('Calculated From Verified Payment, Refund And Settlement Events',style:TextStyle(fontSize:10,color:Colors.grey)),if(balanceError!=null)Text(balanceError!,maxLines:2,overflow:TextOverflow.ellipsis,style:const TextStyle(color:Colors.red,fontSize:10))]))]))),
   Row(children:[
    Expanded(child:_metric('Events',rows.length.toString())),
    Expanded(child:_metric('Captured',_evMoney(captured/100))),
    Expanded(child:_metric('Refunded',_evMoney(refunded/100))),
    Expanded(child:_metric('Risk',rows.where((r)=>isRisk((r['event_type']??'').toString())).length.toString())),
   ]),const SizedBox(height:10),
   Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:TextField(controller:searchCtrl,decoration:InputDecoration(prefixIcon:const Icon(Icons.search),hintText:'Search Payment ID, Email, Phone…',border:const OutlineInputBorder(),suffixIcon:search.isEmpty?null:IconButton(onPressed:(){searchCtrl.clear();setState(()=>search='');},icon:const Icon(Icons.close))),onChanged:(v)=>setState(()=>search=v))),
   const SizedBox(height:10),
   Padding(padding:const EdgeInsets.symmetric(horizontal:16),child:DropdownButtonFormField<String>(value:eventType,isExpanded:true,decoration:const InputDecoration(labelText:'Event Name',border:OutlineInputBorder(),prefixIcon:Icon(Icons.filter_list)),items:[const DropdownMenuItem(value:'all',child:Text('All Event Names')),for(final t in eventTypes)DropdownMenuItem(value:t,child:Text(t))],onChanged:(v){setState(()=>eventType=v??'all');load();})),
   SizedBox(height:44,child:ListView(scrollDirection:Axis.horizontal,padding:const EdgeInsets.symmetric(horizontal:12),children:[
    for(final f in [('all','All Time'),('today','Today'),('7','7 Day'),('30','30 Day'),('6m','6 Month'),('1y','1 Year')])
     Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(label:Text(f.$2),selected:period==f.$1,onSelected:(_){setState(()=>period=f.$1);load();})),
   ])),
   if(error!=null)Padding(padding:const EdgeInsets.all(14),child:Text(error!,style:const TextStyle(color:Colors.red))),
   if(loading&&rows.isEmpty)const Padding(padding:EdgeInsets.all(30),child:Center(child:CircularProgressIndicator())),
   if(!loading&&visible.isEmpty&&error==null)const Padding(padding:EdgeInsets.all(36),child:Center(child:Text('No Events Yet. Verified Razorpay Webhooks Will Appear Here.'))),
   for(final r in visible)_eventRecord(r),
   if(loadingMore)const Padding(padding:EdgeInsets.all(18),child:Center(child:CircularProgressIndicator())),
   if(more&&!loadingMore)Padding(padding:const EdgeInsets.all(16),child:OutlinedButton.icon(onPressed:()=>load(reset:false),icon:const Icon(Icons.expand_more),label:const Text('Load More Events'))),
  ])));
 }
 Widget _groupChip(String key,String label,IconData icon)=>Padding(padding:const EdgeInsets.only(right:5),child:ChoiceChip(avatar:Icon(icon,size:16),label:Text('$label  '+groupCount(key).toString()),selected:group==key,onSelected:(_){setState(() { group=key; eventType='all'; });load();}));
 Widget _metric(String label,String value)=>Padding(padding:const EdgeInsets.symmetric(vertical:14),child:Column(children:[Text(value,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w900)),Text(label,style:const TextStyle(fontSize:10,color:Colors.grey))]));
 Widget _eventRecord(Map<String,dynamic> r){
  final type=(r['event_type']??'Unknown Event').toString(),bad=isRisk(type),amount=(r['amount_paise'] as num?)??0;
  return InkWell(onTap:()=>_showDetails(r),child:Container(padding:const EdgeInsets.symmetric(horizontal:16,vertical:13),decoration:BoxDecoration(border:Border(bottom:BorderSide(color:Theme.of(context).dividerColor))),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
   CircleAvatar(radius:19,backgroundColor:bad?Colors.red.withValues(alpha:.1):Colors.green.withValues(alpha:.1),child:Icon(_rpGroupIcons[(r['category']??'').toString()]??Icons.receipt_long_outlined,color:bad?Colors.red:Colors.green,size:19)),
   const SizedBox(width:12),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
    Row(children:[Expanded(child:Text(type,style:const TextStyle(fontSize:13,fontWeight:FontWeight.w800))),Icon(r['signature_verified']==true?Icons.verified_user_outlined:Icons.gpp_bad_outlined,size:15,color:r['signature_verified']==true?Colors.green:Colors.red)]),
    Text((r['entity_id']??'—').toString(),style:const TextStyle(fontFamily:'monospace',fontSize:11)),
    Text([r['status'],r['email']??r['contact']].where((v)=>v!=null&&v.toString().isNotEmpty).join(' · '),style:const TextStyle(fontSize:11,color:Colors.grey)),
    Text(_evDate(r['created_at']),style:const TextStyle(fontSize:10,color:Colors.grey)),
   ])),if(amount>0)Text(_evMoney(amount/100),style:const TextStyle(fontWeight:FontWeight.w800,fontSize:12)),const Icon(Icons.chevron_right,size:18),
  ])));
 }
 void _showDetails(Map<String,dynamic> row){
  showModalBottomSheet<void>(context:context,isScrollControlled:true,showDragHandle:true,builder:(ctx)=>DefaultTabController(length:2,child:SafeArea(child:SizedBox(height:MediaQuery.of(ctx).size.height*.78,child:Column(children:[
   Padding(padding:const EdgeInsets.all(16),child:Row(children:[const Icon(Icons.receipt_long_outlined),const SizedBox(width:8),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Event Details',style:TextStyle(fontSize:18,fontWeight:FontWeight.w900)),Text(row['event_type']?.toString()??'Razorpay Event',style:const TextStyle(fontSize:12,color:Colors.grey))])),IconButton(onPressed:()=>_copy(row['payload']),icon:const Icon(Icons.copy_all_outlined))])),
   const TabBar(tabs:[Tab(text:'Details'),Tab(text:'Raw')]),
   Expanded(child:TabBarView(children:[
    ListView(padding:const EdgeInsets.all(16),children:[for(final k in ['event_id','event_type','category','account_id','entity_type','entity_id','amount_paise','currency','status','contact','email','error_code','error_description','signature_verified','handled','handler_note','event_created_at','created_at'])if(row[k]!=null)_eventDetail(k,row[k])]),
    SingleChildScrollView(padding:const EdgeInsets.all(16),child:SelectableText(const JsonEncoder.withIndent('  ').convert(row['payload']??{}),style:const TextStyle(fontFamily:'monospace',fontSize:11))),
   ])),
  ])))));
 }
 Future<void> _copy(dynamic value)async{await Clipboard.setData(ClipboardData(text:const JsonEncoder.withIndent('  ').convert(value??{})));if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Raw Event Copied.')));}
}

class AdminShiprocketEventsPage extends StatefulWidget {
  const AdminShiprocketEventsPage({super.key});
  @override State<AdminShiprocketEventsPage> createState()=>_AdminShiprocketEventsPageState();
}
class _AdminShiprocketEventsPageState extends State<AdminShiprocketEventsPage>{
  List<Map<String,dynamic>> rows=[];bool loading=true,balanceLoading=true,retrying=false,more=false,loadingMore=false;num? balance;String filter='all',period='all',search='';String? error,balanceError;int offset=0;
  @override void initState(){super.initState();load();loadBalance();}
  Future<void> load({bool reset=true})async{
    if(reset){offset=0;setState(()=>loading=true);}else{setState(()=>loadingMore=true);}
    try{dynamic q=Supabase.instance.client.from('shiprocket_webhook_events').select('id,event_fingerprint,event_type,event_status,awb_code,shipment_id,return_id,order_id,status_text,event_time,received_at,processed_at,matched,error_message,payload,source,retry_count,duplicate_count,last_received_at');
      final now=DateTime.now();DateTime? from;if(period=='today')from=DateTime(now.year,now.month,now.day);if(period=='7')from=DateTime(now.year,now.month,now.day).subtract(const Duration(days:6));if(period=='30')from=DateTime(now.year,now.month,now.day).subtract(const Duration(days:29));if(period=='6m')from=DateTime(now.year,now.month-6,now.day);if(period=='1y')from=DateTime(now.year-1,now.month,now.day);if(from!=null)q=q.gte('received_at',from.toUtc().toIso8601String());
      if(filter=='failed')q=q.eq('event_status','failed');if(filter=='processed')q=q.eq('event_status','processed');if(filter=='unmatched')q=q.eq('matched',false);if(filter=='ndr')q=q.or('event_type.ilike.%ndr%,status_text.ilike.%ndr%,status_text.ilike.%undeliver%,status_text.ilike.%non delivery%');if(filter=='reverse')q=q.not('return_id','is',null);
      final data=await q.order('received_at',ascending:false).order('id',ascending:false).range(offset,offset+99);final page=List<Map<String,dynamic>>.from(data);
      if(mounted)setState(()=>rows=reset?page:[...rows,...page]);offset=rows.length;more=page.length==100;error=null;
    }catch(e){error='Could Not Load Events. Confirm Admin Role And Event Read Permissions. $e';}
    if(mounted)setState(()=>loading=false);if(mounted)setState(()=>loadingMore=false);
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
  Future<void> copyCsv()async{
    String cell(dynamic v)=>'"'+(v??'').toString().replaceAll('"','""')+'"';
    final lines=<String>['Event ID,Event Type,Status,AWB,Shipment ID,Return ID,Order ID,Event Time,Received At,Matched,Retry Count,Duplicate Count,Error,Payload'];
    for(final r in visible){lines.add([r['id'],r['event_type'],r['event_status'],r['awb_code'],r['shipment_id'],r['return_id'],r['order_id'],r['event_time'],r['received_at'],r['matched'],r['retry_count'],r['duplicate_count'],r['error_message'],jsonEncode(r['payload'])].map(cell).join(','));}
    await Clipboard.setData(ClipboardData(text:lines.join('\r\n')));
    if(mounted)ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content:Text('Filtered CSV Copied To Clipboard.')));
  }
  List<Map<String,dynamic>> get visible=>rows.where((r){
    final s=(r['event_status']??'').toString().toLowerCase(),t=(r['event_type']??'').toString().toLowerCase();
    final ok=filter=='all'||(filter=='processed'&&s=='processed')||(filter=='failed'&&s=='failed')||(filter=='unmatched'&&r['matched']==false)||(filter=='ndr'&&t.contains('ndr'))||(filter=='reverse'&&(r['return_id']!=null||t.contains('return')||t.contains('reverse')));
    final q=search.toLowerCase(),hay=[r['awb_code'],r['status_text'],r['event_type'],r['event_status'],r['order_id'],r['error_message'],r['payload']].join(' ').toLowerCase();
    return ok&&(q.isEmpty||hay.contains(q));
  }).toList();
  @override Widget build(BuildContext context)=>Scaffold(appBar:AppBar(title:const Text('Shiprocket Events'),actions:[IconButton(tooltip:'Copy Filtered CSV',onPressed:visible.isEmpty?null:copyCsv,icon:const Icon(Icons.download_outlined)),IconButton(onPressed:loading||balanceLoading?null:(){load();loadBalance();},icon:const Icon(Icons.refresh))]),body:RefreshIndicator(onRefresh:()async{await load();await loadBalance();},child:ListView(padding:const EdgeInsets.all(16),children:[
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
    Wrap(spacing:7,runSpacing:7,children:[for(final f in [('all','All Events'),('processed','Processed'),('failed','Failed'),('unmatched','Unmatched AWB'),('ndr','NDR'),('reverse','Reverse Pickup')])ChoiceChip(label:Text(f.$2),selected:filter==f.$1,onSelected:(_){setState(()=>filter=f.$1);load();})]),
    SizedBox(height:42,child:ListView(scrollDirection:Axis.horizontal,children:[for(final f in [('all','All Time'),('today','Today'),('7','7 Day'),('30','30 Day'),('6m','6 Month'),('1y','1 Year')])Padding(padding:const EdgeInsets.only(right:6),child:ChoiceChip(label:Text(f.$2),selected:period==f.$1,onSelected:(_){setState(()=>period=f.$1);load();}))])),
    if(loading&&rows.isEmpty)const Center(child:Padding(padding:EdgeInsets.all(28),child:CircularProgressIndicator())),
    if(error!=null)Padding(padding:const EdgeInsets.all(12),child:Text(error!,style:const TextStyle(color:Colors.red))),
    if(!loading&&visible.isEmpty&&error==null)const Padding(padding:EdgeInsets.all(28),child:Center(child:Text('No Shiprocket Events Found'))),
    for(final r in visible)Card(margin:const EdgeInsets.only(bottom:9),child:ListTile(
      onTap:()=>showModalBottomSheet<void>(context:context,isScrollControlled:true,showDragHandle:true,builder:(_)=>_ShiprocketEventDetails(row:r,onRetry:()=>retry(r),retrying:retrying)),
      leading:CircleAvatar(child:Icon(r['event_status']=='failed'?Icons.error_outline:Icons.local_shipping_outlined)),
      title:Text((r['event_type']??'Webhook').toString()+' · '+(r['event_status']??'received').toString().toUpperCase(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w800)),
      subtitle:Text('AWB '+(r['awb_code']??'Not Available').toString()+'\n'+(r['status_text']??r['error_message']??'Webhook Received').toString()+' · '+_evDate(r['received_at']),maxLines:3),isThreeLine:true,trailing:const Icon(Icons.chevron_right),
    )),
    if(loadingMore)const Padding(padding:EdgeInsets.all(16),child:Center(child:CircularProgressIndicator())),
    if(more&&!loadingMore)Padding(padding:const EdgeInsets.all(16),child:OutlinedButton.icon(onPressed:()=>load(reset:false),icon:const Icon(Icons.expand_more),label:const Text('Load More Events'))),
  ])));
}
Widget _shipStat(String label,int value)=>Column(children:[Text(value.toString(),style:const TextStyle(fontSize:17,fontWeight:FontWeight.w900)),Text(label,style:const TextStyle(fontSize:10,color:Colors.grey))]);
class _PaymentEventDetails extends StatelessWidget{
  const _PaymentEventDetails({required this.row});final Map<String,dynamic> row;
  @override Widget build(BuildContext context)=>SafeArea(child:Padding(padding:const EdgeInsets.all(18),child:SingleChildScrollView(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[const Text('Payment Event Details',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),const SizedBox(height:12),for(final e in row.entries.where((e)=>!e.key.startsWith('_')))_eventDetail(e.key,e.value)]))));
}
class _ShiprocketEventDetails extends StatelessWidget{
  const _ShiprocketEventDetails({required this.row,required this.onRetry,required this.retrying});final Map<String,dynamic> row;final VoidCallback onRetry;final bool retrying;
  @override Widget build(BuildContext context)=>DefaultTabController(length:2,child:SafeArea(child:SizedBox(
    height:MediaQuery.of(context).size.height*.8,
    child:Column(children:[
      Padding(padding:const EdgeInsets.all(18),child:Row(children:[
        const Icon(Icons.local_shipping_outlined),const SizedBox(width:10),
        Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          const Text('Shiprocket Event Details',style:TextStyle(fontSize:19,fontWeight:FontWeight.w900)),
          Text('AWB '+(row['awb_code']??'Not Available').toString(),style:const TextStyle(fontSize:12,color:Colors.grey)),
        ])),
        IconButton(tooltip:'Copy Event',onPressed:()=>Clipboard.setData(ClipboardData(text:const JsonEncoder.withIndent('  ').convert(row))),icon:const Icon(Icons.copy_all_outlined)),
      ])),
      const TabBar(tabs:[Tab(text:'Details'),Tab(text:'Raw Payload')]),
      Expanded(child:TabBarView(children:[
        ListView(padding:const EdgeInsets.all(18),children:[
          for(final e in row.entries.where((e)=>e.key!='payload'))_eventDetail(e.key,e.value),
          if(row['event_status']=='failed')Padding(padding:const EdgeInsets.only(top:16),child:SizedBox(width:double.infinity,child:FilledButton.icon(onPressed:retrying?null:onRetry,icon:const Icon(Icons.replay),label:Text(retrying?'Retrying…':'Retry Failed Webhook')))),
        ]),
        SingleChildScrollView(padding:const EdgeInsets.all(18),child:SelectableText(const JsonEncoder.withIndent('  ').convert(row['payload']??{}),style:const TextStyle(fontSize:11,fontFamily:'monospace'))),
      ])),
    ]),
  )));
}
Widget _eventDetail(String label,dynamic value)=>Padding(padding:const EdgeInsets.only(bottom:9),child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
  SizedBox(width:132,child:Text(_evTitle(label),style:const TextStyle(fontSize:10,color:Colors.grey,fontWeight:FontWeight.w700))),
  Expanded(child:SelectableText(value==null?'—':value.toString(),style:const TextStyle(fontSize:12,fontWeight:FontWeight.w600))),
]));
